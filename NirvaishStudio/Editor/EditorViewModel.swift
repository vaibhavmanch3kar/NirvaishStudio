import AVFoundation
import Observation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// What is selected on the timeline.
enum EditorSelection: Equatable {
    case clip(UUID)
    case overlay(UUID)
    case audio(UUID)
}

/// What a tap on the timeline does. While the video plays, a tap stops it
/// at the tapped moment and selects what was tapped, so something just seen
/// can be changed straight away. With the video still, a tap selects the
/// item, or lets go of it when it was already selected.
enum TimelineTap {
    struct Outcome: Equatable {
        var selection: EditorSelection?
        /// The video stops and the playhead goes to the tapped moment.
        var stopsAtTap: Bool
    }

    /// `target` is the tapped item, or nil for an empty part of the timeline.
    static func outcome(isPlaying: Bool, selection: EditorSelection?, target: EditorSelection?) -> Outcome {
        if isPlaying {
            return Outcome(selection: target, stopsAtTap: true)
        }
        return Outcome(selection: selection == target ? nil : target, stopsAtTap: false)
    }
}

/// Which position the Pan & Zoom panel is showing and changing.
enum PanZoomTarget: Equatable {
    case start
    case end
    /// One of the extra positions, by its place in the clip's motion.
    case keyframe(Int)
}

/// Pan & Zoom being set for one clip.
struct PanZoomSession: Equatable {
    var clipID: UUID
    var target: PanZoomTarget = .start
}

/// A clip's Pan & Zoom, for copying to another clip.
struct PanZoomSettings: Equatable {
    var start: FrameBox
    var motion: ClipMotion?
}

enum PanZoomReset {
    case start
    case end
    case all
}

/// What kind of file an import is bringing in.
enum ImportKind {
    case video
    /// A photo placed on the main row as a clip, where it can be panned
    /// and zoomed like a video.
    case photoClip
    case image
    case audio
    /// A second video placed on top of the main one.
    case videoOnTop
}

/// State and actions of one open project: the timeline, undo history,
/// playback, imports and autosave.
@MainActor
@Observable
final class EditorViewModel {
    private(set) var project: Project
    private(set) var playhead: MediaTime = .zero
    /// Where an edge being dragged has caught, for the line on the timeline.
    private(set) var snapGuide: MediaTime?
    private(set) var isPlaying = false
    var selection: EditorSelection?
    /// Timeline zoom: how many points one second occupies.
    var pixelsPerSecond: CGFloat = 60
    var errorMessage: String?
    /// Why the preview cannot be shown, if it cannot.
    private(set) var previewError: String?
    private(set) var isImporting = false
    private(set) var importStatus = ""
    private(set) var history = EditHistory()
    /// True while a voice-over is being recorded.
    private(set) var isRecordingVoice = false
    /// Set while the Pan & Zoom panel is open.
    private(set) var panZoom: PanZoomSession?
    /// Pan & Zoom copied from a clip, to paste on another.
    private(set) var copiedPanZoom: PanZoomSettings?
    /// The changes made since the Pan & Zoom panel opened, for Undo and Redo.
    private var panZoomUndo: [Timeline] = []
    private var panZoomRedo: [Timeline] = []

    let player = AVPlayer()

    static let zoomRange: ClosedRange<CGFloat> = 8...400

    /// The parts of the timeline that decide which tracks the player item
    /// holds. While they are unchanged, only the drawing instructions are
    /// swapped, which avoids a flash in the preview.
    private struct Structure: Equatable {
        struct ClipKey: Equatable {
            var id: UUID
            var mediaID: UUID
            var sourceStart: MediaTime
            var duration: MediaTime
            var speed: Double
            var isAudible: Bool
            var overlap: MediaTime
            var ramp: SpeedRamp?
            var isStill: Bool
        }

        struct OverlayVideoKey: Equatable {
            var id: UUID
            var mediaID: UUID
            var start: MediaTime
            var sourceStart: MediaTime
            var duration: MediaTime
            var isAudible: Bool
        }

        struct AudioKey: Equatable {
            var id: UUID
            var mediaID: UUID
            var start: MediaTime
            var sourceStart: MediaTime
            var duration: MediaTime
            var isAudible: Bool
        }

        var clips: [ClipKey]
        var audio: [AudioKey]
        var overlayVideos: [OverlayVideoKey]

        init(_ timeline: Timeline) {
            clips = timeline.clips.enumerated().map { index, clip in
                ClipKey(
                    id: clip.id, mediaID: clip.mediaID, sourceStart: clip.sourceStart,
                    duration: clip.duration, speed: clip.speed,
                    isAudible: !clip.isMuted && clip.volume > 0,
                    overlap: timeline.overlap(beforeClipAt: index),
                    ramp: clip.speedRamp, isStill: clip.isFreezeFrame
                )
            }
            overlayVideos = timeline.overlays.compactMap { overlay in
                guard let mediaID = overlay.videoMediaID else { return nil }
                return OverlayVideoKey(
                    id: overlay.id, mediaID: mediaID, start: overlay.start,
                    sourceStart: overlay.sourceStart, duration: overlay.duration,
                    isAudible: !overlay.isMuted && overlay.volume > 0
                )
            }
            audio = timeline.audioClips.map { clip in
                AudioKey(
                    id: clip.id, mediaID: clip.mediaID, start: clip.start,
                    sourceStart: clip.sourceStart, duration: clip.duration,
                    isAudible: !clip.isMuted && clip.volume > 0
                )
            }
        }
    }

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    @ObservationIgnored private var interactiveSnapshot: Timeline?
    @ObservationIgnored private var builtStructure: Structure?
    @ObservationIgnored private var isSeekInFlight = false
    @ObservationIgnored private var pendingSeek: CMTime?
    @ObservationIgnored private var voiceRecorder: VoiceRecorder?
    @ObservationIgnored private var voiceStart = MediaTime.zero
    /// The framing a pinch or drag on the preview began from.
    @ObservationIgnored private var panZoomGestureBase: FrameBox?
    /// True while one pinch, drag or slider movement is under way, and
    /// whether it has been given its undo step yet.
    @ObservationIgnored private var panZoomStrokeActive = false
    @ObservationIgnored private var panZoomStrokeRecorded = false

    init(project: Project, store: ProjectStore) {
        var project = project
        let dropped = TimelineEditor.sanitize(&project.timeline, media: project.media)
        self.project = project
        self.store = store
        player.actionAtItemEnd = .pause
        if dropped > 0 {
            // The file as it was is kept beside the repaired one.
            store.keepBackup(of: project.id)
            errorMessage = "\(dropped) item(s) pointed at files that are no longer in this project, or ran past the end of the video, and were removed."
            try? store.save(project)
        }
    }

    // MARK: Derived values

    var duration: MediaTime { project.timeline.duration }
    /// While Pan & Zoom is open, Undo and Redo step through its changes.
    var canUndo: Bool { panZoom != nil ? !panZoomUndo.isEmpty : history.canUndo }
    var canRedo: Bool { panZoom != nil ? !panZoomRedo.isEmpty : history.canRedo }
    var mediaDirectory: URL { store.mediaDirectory(for: project.id) }
    /// The backwards copy being written, if any.
    @ObservationIgnored private var reverseTask: Task<Void, Never>?
    var hasClips: Bool { !project.timeline.clips.isEmpty }

    var selectedClipID: UUID? {
        if case .clip(let id) = selection { return id }
        return nil
    }

    var selectedClip: Clip? {
        guard let id = selectedClipID else { return nil }
        return project.timeline.clips.first { $0.id == id }
    }

    var selectedClipIndex: Int? {
        guard let id = selectedClipID else { return nil }
        return project.timeline.index(ofClip: id)
    }

    var selectedOverlay: Overlay? {
        guard case .overlay(let id) = selection else { return nil }
        return project.timeline.overlays.first { $0.id == id }
    }

    var selectedAudio: AudioClip? {
        guard case .audio(let id) = selection else { return nil }
        return project.timeline.audioClips.first { $0.id == id }
    }

    /// Overlays showing at the playhead, lowest row first, each as it looks
    /// at this moment of its animation.
    var visibleOverlays: [Overlay] {
        let timeline = project.timeline
        return timeline.overlays
            .filter { playhead >= $0.start && playhead < $0.end }
            // A hidden row is not in the picture, and a locked one is not
            // to be moved, so neither gets a touch area.
            .filter {
                let state = timeline.state(of: .overlay($0.lane))
                return !state.isHidden && !state.isLocked
            }
            .sorted { $0.lane < $1.lane }
            .map { $0.resolved(at: localTime(in: $0)) }
    }

    /// The playhead measured from the overlay's start, kept inside it.
    func localTime(in overlay: Overlay) -> MediaTime {
        (playhead - overlay.start).clamped(.zero, overlay.duration)
    }

    func hasKeyframeAtPlayhead(_ overlay: Overlay) -> Bool {
        overlay.keyframeIndex(near: localTime(in: overlay)) != nil
    }

    /// Whether the playhead is on the overlay, so a keyframe can be set.
    func playheadIsOn(_ overlay: Overlay) -> Bool {
        playhead >= overlay.start && playhead <= overlay.end
    }

    func mediaURL(for clip: Clip) -> URL? {
        guard let item = project.mediaItem(for: clip) else { return nil }
        return mediaDirectory.appendingPathComponent(item.fileName)
    }

    func title(for overlay: Overlay) -> String {
        switch overlay.content {
        case .text(let style):
            return style.text.isEmpty ? "Text" : style.text
        case .image(let mediaID):
            return project.mediaItem(id: mediaID)?.originalName ?? "Photo"
        case .video(let mediaID):
            return project.mediaItem(id: mediaID)?.originalName ?? "Video"
        }
    }

    func title(for audio: AudioClip) -> String {
        project.mediaItem(id: audio.mediaID)?.originalName ?? "Audio"
    }

    /// Where an overlay sits inside a preview of the given size, before rotation.
    func overlayFrame(_ overlay: Overlay, in viewSize: CGSize) -> CGRect {
        let reference = project.canvas.renderSize(shortSide: 720)
        let renderSize = CGSize(width: reference.width, height: reference.height)
        let pixels = OverlayRenderer.pixelSize(of: overlay, project: project, renderSize: renderSize)
        let scale = viewSize.width / renderSize.width
        let size = CGSize(width: pixels.width * scale, height: pixels.height * scale)
        return CGRect(
            x: CGFloat(overlay.centerX) * viewSize.width - size.width / 2,
            y: CGFloat(overlay.centerY) * viewSize.height - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    // MARK: Lifecycle

    /// Called when the editor appears.
    func activate() {
        AudioSessionMode.usePlayback()
        if timeObserver == nil {
            let interval = CMTime(value: 1, timescale: 30)
            timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
                MainActor.assumeIsolated {
                    self?.playerTick(time)
                }
            }
        }
        if player.currentItem == nil {
            rebuildPlayerItem()
        }
    }

    /// Called when the editor goes away. Safe to call more than once.
    func teardown() {
        endInteractiveEdit()
        discardVoiceOver()
        pause()
        rebuildTask?.cancel()
        // A backwards copy still being written is abandoned; it deletes
        // what it had written.
        reverseTask?.cancel()
        reverseTask = nil
        if let observer = timeObserver {
            player.removeTimeObserver(observer)
            timeObserver = nil
        }
        player.replaceCurrentItem(with: nil)
        builtStructure = nil
        if pruneUnusedMedia() {
            persist()
        }
        updateProjectThumbnail()
    }

    /// Saves the current state, for example when the app moves to the background.
    func saveNow() {
        persist()
    }

    // MARK: Playback

    func togglePlayback() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        guard player.currentItem != nil, duration > .zero else { return }
        // Starting from the very end plays from the beginning again.
        if playhead >= duration - MediaTime(seconds: 0.05) {
            playhead = .zero
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
        isPlaying = true
    }

    func pause() {
        player.pause()
        isPlaying = false
    }

    /// Moves the playhead while the user drags the timeline.
    func scrub(to time: MediaTime) {
        let target = time.clamped(.zero, duration)
        guard target != playhead else { return }
        playhead = target
        requestSeek(target.cmTime)
    }

    /// A tap on the timeline at `time`, on `target` or on an empty part.
    func tapTimeline(_ target: EditorSelection?, at time: MediaTime) {
        let outcome = TimelineTap.outcome(isPlaying: isPlaying, selection: selection, target: target)
        if outcome.stopsAtTap {
            pause()
            scrub(to: time)
        }
        selection = outcome.selection
    }

    private func playerTick(_ time: CMTime) {
        let playing = player.rate != 0
        if playing {
            playhead = MediaTime(time).clamped(.zero, duration)
        }
        if isPlaying != playing {
            isPlaying = playing
        }
        // The video reached its end, or something paused it, mid-recording.
        if isRecordingVoice && !playing {
            finishVoiceOver()
        }
    }

    /// Frame-accurate seeking that never queues up: while one seek is running,
    /// only the most recent request is kept.
    private func requestSeek(_ time: CMTime) {
        guard player.currentItem != nil else { return }
        if isSeekInFlight {
            pendingSeek = time
            return
        }
        isSeekInFlight = true
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isSeekInFlight = false
                if let next = self.pendingSeek {
                    self.pendingSeek = nil
                    self.requestSeek(next)
                }
            }
        }
    }

    /// Updates what the player shows after the timeline changed.
    private func rebuildPlayerItem() {
        rebuildTask?.cancel()
        let snapshot = project
        let directory = mediaDirectory
        let size = snapshot.canvas.renderSize(shortSide: 720)
        let structure = Structure(snapshot.timeline.rendered())
        rebuildTask = Task { [weak self] in
            do {
                let built = try await CompositionBuilder.build(
                    project: snapshot,
                    mediaDirectory: directory,
                    renderSize: size,
                    frameRate: snapshot.frameRate
                )
                guard !Task.isCancelled, let self else { return }
                if let current = self.player.currentItem, self.builtStructure == structure {
                    // Same clips and sound: only titles or pictures changed.
                    current.videoComposition = built.videoComposition
                    current.audioMix = built.audioMix
                } else {
                    let item = AVPlayerItem(asset: built.asset)
                    item.videoComposition = built.videoComposition
                    item.audioMix = built.audioMix
                    // Keeps voices at their natural pitch at other speeds.
                    item.audioTimePitchAlgorithm = .spectral
                    self.player.replaceCurrentItem(with: item)
                    self.builtStructure = structure
                    self.isSeekInFlight = false
                    self.pendingSeek = nil
                }
                self.previewError = nil
                self.playhead = self.playhead.clamped(.zero, self.duration)
                self.requestSeek(self.playhead.cmTime)
            } catch is CancellationError {
                return
            } catch CompositionError.emptyTimeline {
                guard !Task.isCancelled, let self else { return }
                self.player.replaceCurrentItem(with: nil)
                self.builtStructure = nil
                self.previewError = nil
                self.playhead = .zero
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.player.replaceCurrentItem(with: nil)
                self.builtStructure = nil
                self.previewError = error.localizedDescription
            }
        }
    }

    // MARK: Editing

    /// Runs one edit. If it changes the timeline, the previous state goes on
    /// the undo stack, the project is saved and the preview is updated.
    @discardableResult
    private func apply(_ edit: (inout Timeline) throws -> Void) -> Bool {
        // An edit made elsewhere keeps what Pan & Zoom has set so far.
        applyPanZoom()
        endInteractiveEdit()
        let before = project.timeline
        var working = before
        do {
            try edit(&working)
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
            return false
        }
        // Checked before items are fitted to a shorter video: that fitting
        // may shorten an item on a locked row, and is not the user's edit.
        if before.lockedRowsDiffer(from: working) {
            errorMessage = TimelineEditError.rowLocked.localizedDescription
            Haptics.warning()
            return false
        }
        TimelineEditor.fitAttachments(&working)
        working.pruneRowStates()
        guard working != before else { return false }
        history.record(before)
        project.timeline = working
        timelineDidChange()
        return true
    }

    private func timelineDidChange() {
        if let selection, !exists(selection) {
            self.selection = nil
        }
        if let session = panZoom, project.timeline.index(ofClip: session.clipID) == nil {
            closePanZoom()
        }
        playhead = playhead.clamped(.zero, duration)
        persist()
        rebuildPlayerItem()
    }

    private func exists(_ selection: EditorSelection) -> Bool {
        switch selection {
        case .clip(let id): return project.timeline.index(ofClip: id) != nil
        case .overlay(let id): return project.timeline.overlays.contains { $0.id == id }
        case .audio(let id): return project.timeline.audioClips.contains { $0.id == id }
        }
    }

    // MARK: Rows

    func rowState(_ row: TimelineRow) -> RowState {
        project.timeline.state(of: row)
    }

    /// The row the selected item sits on.
    func row(of selection: EditorSelection) -> TimelineRow? {
        switch selection {
        case .clip: return .main
        case .overlay(let id): return project.timeline.row(ofOverlay: id)
        case .audio(let id): return project.timeline.row(ofAudio: id)
        }
    }

    func isLocked(_ selection: EditorSelection) -> Bool {
        row(of: selection).map { rowState($0).isLocked } ?? false
    }

    /// Locks or unlocks a row. Locking lets go of anything selected on it.
    func setRowLocked(_ locked: Bool, _ row: TimelineRow) {
        changeRow(row) { $0.isLocked = locked }
        if locked, let selection, self.row(of: selection) == row {
            self.selection = nil
        }
    }

    func setRowMuted(_ muted: Bool, _ row: TimelineRow) {
        changeRow(row) { $0.isMuted = muted }
    }

    func setRowHidden(_ hidden: Bool, _ row: TimelineRow) {
        changeRow(row) { $0.isHidden = hidden }
    }

    private func changeRow(_ row: TimelineRow, _ change: (inout RowState) -> Void) {
        pause()
        let changed = apply { timeline in
            var state = timeline.state(of: row)
            change(&state)
            TimelineEditor.setRowState(state, of: row, in: &timeline)
        }
        if changed {
            Haptics.tap()
        }
    }

    func splitAtPlayhead() {
        pause()
        let time = playhead.snapped(toFrameRate: project.frameRate)
        var newSelection: UUID?
        let changed = apply { timeline in
            newSelection = try TimelineEditor.split(at: time, in: &timeline).second
        }
        if changed, let newSelection {
            selection = .clip(newSelection)
            Haptics.tap()
        }
    }

    /// Removes the part of the clip under the playhead that lies before or
    /// after it, in one step.
    func removePart(_ side: TimelineEditor.CutSide) {
        pause()
        let time = playhead.snapped(toFrameRate: project.frameRate)
        var kept: UUID?
        var clipStart = MediaTime.zero
        if let index = project.timeline.clipIndex(containing: time) {
            clipStart = project.timeline.startTime(ofClipAt: index)
        }
        let changed = apply { timeline in
            kept = try TimelineEditor.removePart(side, of: time, in: &timeline)
        }
        if changed, let kept {
            selection = .clip(kept)
            if side == .before {
                // What was under the playhead is now where the clip begins.
                scrub(to: clipStart)
            }
            Haptics.tap()
        }
    }

    func deleteSelected() {
        guard let selection else { return }
        pause()
        let changed = apply { timeline in
            switch selection {
            case .clip(let id): try TimelineEditor.remove(clipID: id, from: &timeline)
            case .overlay(let id): try TimelineEditor.removeOverlay(id: id, from: &timeline)
            case .audio(let id): try TimelineEditor.removeAudio(id: id, from: &timeline)
            }
        }
        if changed {
            Haptics.tap()
        }
    }

    func duplicateSelected() {
        guard let selection else { return }
        pause()
        var copy: EditorSelection?
        let changed = apply { timeline in
            switch selection {
            case .clip(let id): copy = .clip(try TimelineEditor.duplicate(clipID: id, in: &timeline))
            case .overlay(let id): copy = .overlay(try TimelineEditor.duplicateOverlay(id: id, in: &timeline))
            case .audio(let id): copy = .audio(try TimelineEditor.duplicateAudio(id: id, in: &timeline))
            }
        }
        if changed {
            self.selection = copy
            Haptics.tap()
        }
    }

    /// Moves the selected clip one place earlier (-1) or later (+1).
    func moveSelected(by offset: Int) {
        guard let id = selectedClipID, let index = selectedClipIndex else { return }
        let target = index + offset
        guard target >= 0, target < project.timeline.clips.count else { return }
        pause()
        if apply({ try TimelineEditor.move(clipID: id, toIndex: target, in: &$0) }) {
            Haptics.tap()
        }
    }

    func canMoveSelected(by offset: Int) -> Bool {
        guard let index = selectedClipIndex else { return false }
        let target = index + offset
        return target >= 0 && target < project.timeline.clips.count
    }

    func setVolume(_ volume: Double, forClip id: UUID) {
        apply { try TimelineEditor.setVolume(clipID: id, volume: volume, in: &$0) }
    }

    func setMuted(_ muted: Bool, forClip id: UUID) {
        apply { try TimelineEditor.setMuted(clipID: id, muted: muted, in: &$0) }
    }

    func setAudioVolume(_ volume: Double, forAudio id: UUID) {
        apply { try TimelineEditor.setAudioVolume(id: id, volume: volume, in: &$0) }
    }

    func setAudioMuted(_ muted: Bool, forAudio id: UUID) {
        apply { try TimelineEditor.setAudioMuted(id: id, muted: muted, in: &$0) }
    }

    func setAudioFades(fadeIn: MediaTime, fadeOut: MediaTime, forAudio id: UUID) {
        apply { try TimelineEditor.setAudioFades(id: id, fadeIn: fadeIn, fadeOut: fadeOut, in: &$0) }
    }

    /// Adds a title at the playhead and selects it. Returns false if it could
    /// not be added.
    @discardableResult
    func addText() -> Bool {
        pause()
        var newID: UUID?
        let changed = apply { timeline in
            var style = self.project.preset?.textStyle ?? TextStyle(text: "")
            style.text = "Your text"
            newID = try TimelineEditor.addOverlay(
                .text(style),
                at: self.playhead,
                size: Overlay.defaultTextSize,
                in: &timeline
            )
        }
        if changed, let newID {
            selection = .overlay(newID)
            Haptics.tap()
        }
        return changed
    }

    func undo() {
        if panZoom != nil {
            stepPanZoom(from: &panZoomUndo, to: &panZoomRedo)
            return
        }
        endInteractiveEdit()
        pause()
        guard let previous = history.undo(current: project.timeline) else { return }
        project.timeline = previous
        timelineDidChange()
        Haptics.tap()
    }

    func redo() {
        if panZoom != nil {
            stepPanZoom(from: &panZoomRedo, to: &panZoomUndo)
            return
        }
        endInteractiveEdit()
        pause()
        guard let next = history.redo(current: project.timeline) else { return }
        project.timeline = next
        timelineDidChange()
        Haptics.tap()
    }

    // MARK: Edits made by dragging

    /// Starts a drag. Everything until `endInteractiveEdit` is one undo step.
    func beginInteractiveEdit() {
        guard interactiveSnapshot == nil else { return }
        pause()
        interactiveSnapshot = project.timeline
    }

    /// Applies `edit` to the timeline as it was when the drag began, so the
    /// caller passes the total movement so far, not the latest step.
    private func updateInteractiveEdit(refreshPreview: Bool, _ edit: (inout Timeline, Timeline) throws -> Void) {
        // Pan & Zoom keeps its own running changes; a drag elsewhere would
        // start again from the snapshot and lose them.
        guard panZoom == nil else { return }
        guard let snapshot = interactiveSnapshot else { return }
        var working = snapshot
        do {
            try edit(&working, snapshot)
        } catch {
            return
        }
        guard !snapshot.lockedRowsDiffer(from: working) else { return }
        guard working != project.timeline else { return }
        project.timeline = working
        if refreshPreview {
            rebuildPlayerItem()
        }
    }

    func endInteractiveEdit() {
        snapGuide = nil
        // Pan & Zoom holds the snapshot until Apply or Cancel.
        guard panZoom == nil else { return }
        guard let snapshot = interactiveSnapshot else { return }
        interactiveSnapshot = nil
        var finished = project.timeline
        TimelineEditor.fitAttachments(&finished)
        finished.pruneRowStates()
        project.timeline = finished
        guard finished != snapshot else { return }
        history.record(snapshot)
        timelineDidChange()
        Haptics.tap()
    }

    private func dragDelta(_ seconds: Double) -> MediaTime {
        let time = MediaTime(seconds: abs(seconds)).snapped(toFrameRate: project.frameRate)
        return seconds < 0 ? MediaTime(ticks: -time.ticks) : time
    }

    /// How near, in time, a dragged edge must come to catch: ten points on
    /// screen at the present zoom.
    private var snapTolerance: MediaTime {
        MediaTime(seconds: 10 / Double(max(pixelsPerSecond, 1)))
    }

    /// Shows where a dragged edge has caught, with a tap of the motor when
    /// it catches somewhere new.
    private func showSnap(_ point: MediaTime?) {
        guard point != snapGuide else { return }
        if point != nil {
            Haptics.tap()
        }
        snapGuide = point
    }

    /// Trims a main-track clip. `deltaSeconds` is how far the finger has moved
    /// since the drag began; positive is to the right. The end of a clip
    /// catches on the playhead and on the ends of titles and sounds; its
    /// start catches on the playhead, which trims it up to there.
    func updateTrim(clipID: UUID, edge: TrimEdge, deltaSeconds: Double) {
        let delta = dragDelta(deltaSeconds)
        let tolerance = snapTolerance
        let playhead = self.playhead
        var caught: MediaTime?
        updateInteractiveEdit(refreshPreview: false) { working, snapshot in
            guard let index = snapshot.index(ofClip: clipID),
                  let item = self.project.mediaItem(for: snapshot.clips[index]) else { return }
            let clip = snapshot.clips[index]
            let start = snapshot.startTime(ofClipAt: index)
            let snapped: (delta: MediaTime, point: MediaTime?)
            switch edge {
            case .leading:
                snapped = TimelineSnap.adjust(delta, edges: [start], points: [playhead], tolerance: tolerance)
                try TimelineEditor.trimLeading(clipID: clipID, by: snapped.delta, in: &working)
            case .trailing:
                let points = TimelineSnap.points(in: snapshot, playhead: playhead, excluding: nil, includeClipEdges: false)
                snapped = TimelineSnap.adjust(delta, edges: [start + clip.duration], points: points, tolerance: tolerance)
                try TimelineEditor.trimTrailing(
                    clipID: clipID, by: snapped.delta, mediaDuration: item.duration, in: &working
                )
            }
            // The line is shown only when the clip really got there: a trim
            // can stop short at the end of the file.
            if let after = working.clips.first(where: { $0.id == clipID }) {
                let wanted = edge == .leading ? MediaTime(ticks: -snapped.delta.ticks) : snapped.delta
                if after.duration - clip.duration == wanted {
                    caught = snapped.point
                }
            }
        }
        showSnap(caught)
    }

    /// Slides an overlay or audio clip along the timeline.
    func updateMove(_ target: EditorSelection, deltaSeconds: Double) {
        let delta = dragDelta(deltaSeconds)
        let tolerance = snapTolerance
        let playhead = self.playhead
        var caught: MediaTime?
        updateInteractiveEdit(refreshPreview: false) { working, snapshot in
            // Either end of the item can catch on the playhead, on a join
            // between clips, or on the end of another item.
            func snapped(_ start: MediaTime, _ end: MediaTime, id: UUID) -> (delta: MediaTime, point: MediaTime?) {
                let points = TimelineSnap.points(in: snapshot, playhead: playhead, excluding: id, includeClipEdges: true)
                return TimelineSnap.adjust(delta, edges: [start, end], points: points, tolerance: tolerance)
            }
            switch target {
            case .overlay(let id):
                guard let item = snapshot.overlays.first(where: { $0.id == id }) else { return }
                let result = snapped(item.start, item.end, id: id)
                try TimelineEditor.moveOverlay(id: id, toStart: item.start + result.delta, in: &working)
                if let moved = working.overlays.first(where: { $0.id == id }),
                   moved.start == result.point || moved.end == result.point {
                    caught = result.point
                }
            case .audio(let id):
                guard let item = snapshot.audioClips.first(where: { $0.id == id }) else { return }
                let result = snapped(item.start, item.end, id: id)
                try TimelineEditor.moveAudio(id: id, toStart: item.start + result.delta, in: &working)
                if let moved = working.audioClips.first(where: { $0.id == id }),
                   moved.start == result.point || moved.end == result.point {
                    caught = result.point
                }
            case .clip:
                return
            }
        }
        showSnap(caught)
    }

    /// Drags one edge of an overlay or audio clip.
    func updateItemTrim(_ target: EditorSelection, edge: TrimEdge, deltaSeconds: Double) {
        let delta = dragDelta(deltaSeconds)
        let tolerance = snapTolerance
        let playhead = self.playhead
        var caught: MediaTime?
        updateInteractiveEdit(refreshPreview: false) { working, snapshot in
            func snapped(_ start: MediaTime, _ end: MediaTime, id: UUID) -> (delta: MediaTime, point: MediaTime?) {
                let points = TimelineSnap.points(in: snapshot, playhead: playhead, excluding: id, includeClipEdges: true)
                return TimelineSnap.adjust(
                    delta, edges: [edge == .leading ? start : end], points: points, tolerance: tolerance
                )
            }
            switch target {
            case .overlay(let id):
                guard let overlay = snapshot.overlays.first(where: { $0.id == id }) else { return }
                // A video on top cannot be pulled past the ends of its file.
                let length = overlay.videoMediaID.flatMap { self.project.mediaItem(id: $0)?.duration }
                let result = snapped(overlay.start, overlay.end, id: id)
                try TimelineEditor.trimOverlay(id: id, edge: edge, by: result.delta, mediaDuration: length, in: &working)
                if let after = working.overlays.first(where: { $0.id == id }),
                   (edge == .leading ? after.start : after.end) == result.point {
                    caught = result.point
                }
            case .audio(let id):
                guard let clip = snapshot.audioClips.first(where: { $0.id == id }),
                      let item = self.project.mediaItem(id: clip.mediaID) else { return }
                let result = snapped(clip.start, clip.end, id: id)
                try TimelineEditor.trimAudio(
                    id: id, edge: edge, by: result.delta, mediaDuration: item.duration, in: &working
                )
                if let after = working.audioClips.first(where: { $0.id == id }),
                   (edge == .leading ? after.start : after.end) == result.point {
                    caught = result.point
                }
            case .clip:
                return
            }
        }
        showSnap(caught)
    }

    /// Moves and resizes an overlay on the preview. `dx` and `dy` are
    /// fractions of the canvas; `scale` multiplies the size it had when the
    /// drag began.
    func updateOverlayGeometry(id: UUID, dx: Double, dy: Double, scale: Double) {
        updateInteractiveEdit(refreshPreview: true) { working, snapshot in
            guard var overlay = snapshot.overlays.first(where: { $0.id == id }) else { return }
            if overlay.isAnimated {
                // An animated overlay records the change as a keyframe at
                // the playhead instead of moving the whole animation.
                let local = self.localTime(in: overlay)
                var state = overlay.state(at: local)
                state.centerX += dx
                state.centerY += dy
                state.size *= scale
                try TimelineEditor.setKeyframe(overlayID: id, at: local, state: state, in: &working)
            } else {
                overlay.centerX += dx
                overlay.centerY += dy
                overlay.size *= scale
                try TimelineEditor.updateOverlay(overlay, in: &working)
            }
        }
    }

    // MARK: Keyframes

    /// Adds a keyframe at the playhead holding the overlay as it looks now,
    /// or removes the one that is there.
    func toggleKeyframe(forOverlay id: UUID) {
        guard let overlay = project.timeline.overlays.first(where: { $0.id == id }) else { return }
        let local = localTime(in: overlay)
        let changed = apply { timeline in
            if overlay.keyframeIndex(near: local) != nil {
                try TimelineEditor.removeKeyframe(overlayID: id, at: local, in: &timeline)
            } else {
                try TimelineEditor.setKeyframe(overlayID: id, at: local, state: overlay.state(at: local), in: &timeline)
            }
        }
        if changed { Haptics.tap() }
    }

    func clearKeyframes(forOverlay id: UUID) {
        guard let overlay = project.timeline.overlays.first(where: { $0.id == id }) else { return }
        let local = localTime(in: overlay)
        apply { try TimelineEditor.clearKeyframes(overlayID: id, keepingStateAt: local, in: &$0) }
    }

    // MARK: Sound tools

    func setAudioRole(_ role: AudioRole, forAudio id: UUID) {
        apply { try TimelineEditor.setAudioRole(id: id, role: role, in: &$0) }
    }

    func setAudioDucking(_ ducks: Bool, forAudio id: UUID) {
        apply { try TimelineEditor.setAudioDucking(id: id, ducks: ducks, in: &$0) }
    }

    /// Whether the selected clip has sound that the sound tools can use.
    var selectedClipHasSound: Bool {
        guard let clip = selectedClip, let item = project.mediaItem(for: clip) else { return false }
        return item.hasAudio && !clip.isMuted && !clip.isFreezeFrame
    }

    /// Moves the selected clip's sound onto an audio row of its own.
    func detachAudioFromSelectedClip() {
        guard let clip = selectedClip else { return }
        let hasAudio = project.mediaItem(for: clip)?.hasAudio ?? false
        var newID: UUID?
        let changed = apply { timeline in
            newID = try TimelineEditor.detachAudio(clipID: clip.id, mediaHasAudio: hasAudio, in: &timeline)
        }
        if changed, let newID {
            selection = .audio(newID)
            Haptics.success()
        }
    }

    /// Finds the quiet stretches of the selected clip and cuts them out.
    func removeSilencesFromSelectedClip() async {
        guard let clip = selectedClip, let item = project.mediaItem(for: clip), !isImporting else { return }
        guard item.hasAudio, !clip.isMuted, !clip.isFreezeFrame else {
            errorMessage = TimelineEditError.noSound.localizedDescription
            return
        }
        guard clip.speedRamp == nil else {
            errorMessage = TimelineEditError.speedRamped.localizedDescription
            return
        }
        endInteractiveEdit()
        pause()
        isImporting = true
        importStatus = "Looking for silences…"
        defer { isImporting = false }
        do {
            let window = 0.05
            let envelope = try await AudioAnalyzer.envelope(
                of: mediaDirectory.appendingPathComponent(item.fileName),
                from: clip.sourceStart, duration: clip.sourceDuration, windowSeconds: window
            )
            // Found in the source's time; on the timeline they are shorter
            // or longer by the clip's speed.
            let speed = max(clip.speed, 0.01)
            let silences = SilenceDetector.silences(envelope: envelope, windowSeconds: window)
                .map { (start: $0.start / speed, end: $0.end / speed) }
            guard !silences.isEmpty else {
                errorMessage = "No silence longer than about half a second was found in this clip."
                return
            }
            var removed = 0
            let changed = apply { timeline in
                removed = try TimelineEditor.cutOut(clipID: clip.id, ranges: silences, in: &timeline)
            }
            if changed {
                Haptics.success()
                errorMessage = removed == 1
                    ? "One silence was cut out. Titles and added sound stay where they were; Undo puts it back."
                    : "\(removed) silences were cut out. Titles and added sound stay where they were; Undo puts them back."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The selected clip or audio clip, if it has sound captions can be made from.
    var canMakeCaptions: Bool {
        if selectedClip != nil { return selectedClipHasSound }
        if let audio = selectedAudio { return !audio.isMuted }
        return false
    }

    /// Turns the speech of the selected clip or audio clip into titles,
    /// recognised on this phone.
    func makeCaptions(language: CaptionLanguage) async {
        guard !isImporting else { return }
        // Which file, which stretch of it, and where that sits on the timeline.
        let mediaID: UUID
        let sourceStart: MediaTime
        let sourceDuration: MediaTime
        let timelineStart: MediaTime
        let speed: Double
        // A clip whose speed changes: words are placed through its ramp.
        var ramped: Clip?
        if let clip = selectedClip, let index = selectedClipIndex {
            mediaID = clip.mediaID
            sourceStart = clip.sourceStart
            sourceDuration = clip.sourceDuration
            timelineStart = project.timeline.startTime(ofClipAt: index)
            speed = max(clip.speed, 0.01)
            ramped = clip.speedRamp == nil ? nil : clip
        } else if let audio = selectedAudio {
            mediaID = audio.mediaID
            sourceStart = audio.sourceStart
            sourceDuration = audio.duration
            timelineStart = audio.start
            speed = 1
        } else {
            return
        }
        guard let item = project.mediaItem(id: mediaID) else { return }
        endInteractiveEdit()
        pause()
        guard await CaptionService.requestPermission() else {
            errorMessage = CaptionError.notAllowed.localizedDescription
            return
        }
        isImporting = true
        importStatus = "Listening to the clip…"
        defer { isImporting = false }
        do {
            let sound = try await AudioAnalyzer.extractAudio(
                of: mediaDirectory.appendingPathComponent(item.fileName),
                from: sourceStart, duration: sourceDuration
            )
            defer { try? FileManager.default.removeItem(at: sound) }
            let words = try await CaptionService.transcribe(sound, language: language).map { word -> CaptionWord in
                if let ramped {
                    let from = ramped.timelineOffset(atSourceOffset: MediaTime(seconds: word.start)).seconds
                    let to = ramped.timelineOffset(atSourceOffset: MediaTime(seconds: word.start + word.duration)).seconds
                    return CaptionWord(text: word.text, start: timelineStart.seconds + from, duration: max(to - from, 0.01))
                }
                return CaptionWord(
                    text: word.text,
                    start: timelineStart.seconds + word.start / speed,
                    duration: word.duration / speed
                )
            }
            let lines = CaptionBuilder.lines(from: words)
            var style = project.preset?.textStyle ?? TextStyle(text: "")
            style.hasBackground = true
            var added: [UUID] = []
            let changed = apply { timeline in
                added = try TimelineEditor.addCaptions(lines, style: style, in: &timeline)
            }
            if changed, let first = added.first {
                selection = .overlay(first)
                Haptics.success()
                errorMessage = "\(added.count) caption\(added.count == 1 ? "" : "s") added as titles. Read them through: speech recognition makes mistakes, and each one can be edited."
            } else {
                errorMessage = CaptionError.nothingHeard.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Applies a clip's speed, framing, look and transition while its editor
    /// is open.
    func updateClipDraft(_ clip: Clip) {
        updateInteractiveEdit(refreshPreview: true) { working, _ in
            try TimelineEditor.updateClip(clip, in: &working)
        }
    }

    // MARK: Edit Doctor

    /// Makes one of Edit Doctor's fixes, as an ordinary edit with its own
    /// undo step. False when nothing changed; `errorMessage` then says why,
    /// if there is a reason.
    @discardableResult
    func applyDoctorFix(_ fix: DoctorFix) -> Bool {
        pause()
        let project = self.project
        return apply { timeline in
            try ProjectDoctor.apply(fix, to: project, in: &timeline)
        }
    }

    /// Selects the item a finding is about and moves the playhead to it.
    func show(_ target: DoctorTarget) {
        pause()
        let timeline = project.timeline
        switch target {
        case .clip(let id):
            guard let index = timeline.index(ofClip: id) else { return }
            selection = .clip(id)
            scrub(to: timeline.startTime(ofClipAt: index))
        case .overlay(let id):
            guard let overlay = timeline.overlays.first(where: { $0.id == id }) else { return }
            selection = .overlay(id)
            scrub(to: overlay.start)
        case .audio(let id):
            guard let audio = timeline.audioClips.first(where: { $0.id == id }) else { return }
            selection = .audio(id)
            scrub(to: audio.start)
        }
    }

    // MARK: Pan & Zoom

    var panZoomClip: Clip? {
        guard let id = panZoom?.clipID else { return nil }
        return project.timeline.clips.first { $0.id == id }
    }

    var canPanZoomSelection: Bool {
        guard let clip = selectedClip else { return false }
        return !isLocked(.clip(clip.id))
    }

    /// How the clip's picture sits in this project's canvas.
    func pictureGeometry(for clip: Clip) -> PictureGeometry? {
        guard let item = project.mediaItem(for: clip) else { return nil }
        return PictureGeometry(
            pixelWidth: item.pixelWidth, pixelHeight: item.pixelHeight,
            framing: clip.framing, canvasAspect: project.canvas.aspect
        )
    }

    /// The framing a position holds.
    func panZoomBox(_ target: PanZoomTarget, of clip: Clip) -> FrameBox {
        switch target {
        case .start:
            return clip.framing.box
        case .end:
            return clip.motion?.end ?? clip.framing.box
        case .keyframe(let index):
            guard let motion = clip.motion, motion.keyframes.indices.contains(index) else { return clip.framing.box }
            return motion.keyframes[index].box
        }
    }

    /// The moment of the video a position belongs to: the clip's first
    /// frame, its last frame, or the place of an extra position. Kept clear
    /// of a transition, where the neighbouring clip is still on screen.
    func panZoomTime(_ target: PanZoomTarget, of clip: Clip) -> MediaTime? {
        let timeline = project.timeline
        guard let index = timeline.index(ofClip: clip.id) else { return nil }
        let start = timeline.startTime(ofClipAt: index)
        let frame = MediaTime(ticks: Int64(MediaTime.timescale) / Int64(max(project.frameRate, 1)))
        let first = start + timeline.overlap(beforeClipAt: index)
        let last = max(first, start + clip.duration - timeline.overlap(beforeClipAt: index + 1) - frame)
        switch target {
        case .start:
            return first
        case .end:
            return last
        case .keyframe(let position):
            guard let motion = clip.motion, motion.keyframes.indices.contains(position) else { return first }
            return (start + clip.duration.scaled(by: motion.keyframes[position].position)).clamped(first, last)
        }
    }

    /// Opens Pan & Zoom for the selected clip. Everything done until Apply
    /// is one undo step.
    func beginPanZoom() {
        guard panZoom == nil, let clip = selectedClip else { return }
        guard !isLocked(.clip(clip.id)) else {
            errorMessage = TimelineEditError.rowLocked.localizedDescription
            Haptics.warning()
            return
        }
        endInteractiveEdit()
        pause()
        panZoom = PanZoomSession(clipID: clip.id, target: .start)
        beginInteractiveEdit()
        showPanZoomTarget()
    }

    /// Keeps the changes.
    func applyPanZoom() {
        guard panZoom != nil else { return }
        closePanZoom()
        endInteractiveEdit()
    }

    private func closePanZoom() {
        panZoom = nil
        panZoomGestureBase = nil
        panZoomStrokeActive = false
        panZoomStrokeRecorded = false
        panZoomUndo = []
        panZoomRedo = []
    }

    /// One step back or forward through the changes made in the panel.
    private func stepPanZoom(from: inout [Timeline], to: inout [Timeline]) {
        guard let session = panZoom, let other = from.popLast() else { return }
        pause()
        panZoomGestureBase = nil
        to.append(project.timeline)
        project.timeline = other
        rebuildPlayerItem()
        // An extra position may no longer be there.
        if case .keyframe(let index) = session.target,
           panZoomClip?.motion?.keyframes.indices.contains(index) != true {
            panZoom?.target = .start
        }
        Haptics.tap()
    }

    /// A slider is being moved: everything until `endPanZoomStroke` is one
    /// step for Undo.
    func beginPanZoomStroke() {
        panZoomStrokeActive = true
        panZoomStrokeRecorded = false
    }

    func endPanZoomStroke() {
        panZoomStrokeActive = false
        panZoomStrokeRecorded = false
    }

    /// Puts the clip back as it was when the panel opened (or at the last
    /// undo or redo made while it was open).
    func cancelPanZoom() {
        guard panZoom != nil else { return }
        closePanZoom()
        snapGuide = nil
        guard let snapshot = interactiveSnapshot else { return }
        interactiveSnapshot = nil
        if project.timeline != snapshot {
            project.timeline = snapshot
            rebuildPlayerItem()
        }
    }

    /// Shows a position: selects it and moves the playhead to its moment.
    func selectPanZoomTarget(_ target: PanZoomTarget) {
        guard panZoom != nil else { return }
        panZoom?.target = target
        showPanZoomTarget()
        Haptics.tap()
    }

    private func showPanZoomTarget() {
        guard let session = panZoom, let clip = panZoomClip,
              let time = panZoomTime(session.target, of: clip) else { return }
        pause()
        scrub(to: time)
    }

    /// Changes the clip's Start position and motion, keeps them inside what
    /// the picture's shape allows, and shows the result in the preview.
    private func editPanZoom(_ edit: (inout FrameBox, inout ClipMotion?, PictureGeometry, Clip) -> Void) {
        guard let session = panZoom else { return }
        beginInteractiveEdit()
        var working = project.timeline
        guard let index = working.index(ofClip: session.clipID),
              let geometry = pictureGeometry(for: working.clips[index]) else { return }
        let clip = working.clips[index]
        var start = clip.framing.box
        var motion = clip.motion
        edit(&start, &motion, geometry, clip)
        do {
            try TimelineEditor.setPanZoom(
                clipID: session.clipID, start: geometry.clamped(start),
                motion: motion.map { geometry.clamped($0) }, in: &working
            )
        } catch {
            return
        }
        guard working != project.timeline else { return }
        if !(panZoomStrokeActive && panZoomStrokeRecorded) {
            panZoomUndo.append(project.timeline)
            if panZoomUndo.count > 100 { panZoomUndo.removeFirst() }
            panZoomRedo = []
            panZoomStrokeRecorded = true
        }
        project.timeline = working
        rebuildPlayerItem()
    }

    private static func setBox(
        _ box: FrameBox, for target: PanZoomTarget, start: inout FrameBox, motion: inout ClipMotion?
    ) {
        switch target {
        case .start:
            start = box
        case .end:
            // Linked positions are one framing.
            if motion != nil { motion?.end = box } else { start = box }
        case .keyframe(let index):
            if let current = motion, current.keyframes.indices.contains(index) {
                motion?.keyframes[index].box = box
            } else {
                start = box
            }
        }
    }

    /// A pinch or drag on the preview begins.
    func beginPanZoomGesture() {
        guard let session = panZoom, let clip = panZoomClip else { return }
        pause()
        showPanZoomTarget()
        beginPanZoomStroke()
        panZoomGestureBase = panZoomBox(session.target, of: clip)
    }

    /// The fingers on the preview changed (a second one landed, or one
    /// lifted): what follows is measured from the framing as it is now.
    func rebasePanZoomGesture() {
        guard let session = panZoom, let clip = panZoomClip else { return }
        panZoomGestureBase = panZoomBox(session.target, of: clip)
    }

    /// The pinch and drag so far, measured from where the gesture began.
    /// `magnification` multiplies the zoom about the point (`focusX`,
    /// `focusY`); `dx` and `dy` shift the picture. All are fractions of the
    /// canvas.
    func updatePanZoomGesture(magnification: Double, focusX: Double, focusY: Double, dx: Double, dy: Double) {
        guard let session = panZoom else { return }
        if panZoomGestureBase == nil { beginPanZoomGesture() }
        guard let base = panZoomGestureBase else { return }
        editPanZoom { start, motion, geometry, _ in
            let box = geometry.adjusted(
                base, magnification: magnification, focusX: focusX, focusY: focusY, dx: dx, dy: dy
            )
            Self.setBox(box, for: session.target, start: &start, motion: &motion)
        }
    }

    func endPanZoomGesture() {
        panZoomGestureBase = nil
        endPanZoomStroke()
    }

    /// Moves the framing on show by a small step, for people who do not use
    /// pinch and drag. Steps are fractions of the canvas.
    func nudgePanZoom(magnification: Double = 1, dx: Double = 0, dy: Double = 0) {
        guard let session = panZoom else { return }
        showPanZoomTarget()
        editPanZoom { start, motion, geometry, clip in
            let box = geometry.adjusted(
                self.panZoomBox(session.target, of: clip),
                magnification: magnification, focusX: 0.5, focusY: 0.5, dx: dx, dy: dy
            )
            Self.setBox(box, for: session.target, start: &start, motion: &motion)
        }
    }

    /// Sets the zoom of the position on show, keeping the middle of the
    /// frame where it is.
    func setPanZoomZoom(_ zoom: Double) {
        guard let session = panZoom else { return }
        editPanZoom { start, motion, geometry, clip in
            let box = self.panZoomBox(session.target, of: clip)
            guard box.zoom > 0 else { return }
            let changed = geometry.adjusted(
                box, magnification: zoom / box.zoom, focusX: 0.5, focusY: 0.5, dx: 0, dy: 0
            )
            Self.setBox(changed, for: session.target, start: &start, motion: &motion)
        }
    }

    /// Linked: one framing for the whole clip, taken from the position on
    /// show. Unlinked: Start and End are set separately and the picture
    /// glides between them.
    func setPanZoomLinked(_ linked: Bool) {
        guard let session = panZoom else { return }
        editPanZoom { start, motion, _, clip in
            if linked {
                start = self.panZoomBox(session.target, of: clip)
                motion = nil
            } else if motion == nil {
                motion = ClipMotion(endZoom: start.zoom, endOffsetX: start.offsetX, endOffsetY: start.offsetY)
            }
        }
        if linked, case .keyframe = session.target {
            panZoom?.target = .start
            showPanZoomTarget()
        }
        Haptics.tap()
    }

    func resetPanZoom(_ what: PanZoomReset) {
        editPanZoom { start, motion, _, _ in
            switch what {
            case .start:
                start = FrameBox()
            case .end:
                if motion != nil { motion?.end = FrameBox() } else { start = FrameBox() }
            case .all:
                start = FrameBox()
                motion = nil
            }
        }
        if what == .all {
            panZoom?.target = .start
            showPanZoomTarget()
        }
        Haptics.tap()
    }

    /// The easing of the movement that leaves the position on show (for the
    /// End position, of the movement that leaves the Start).
    func panZoomEasing(of clip: Clip, target: PanZoomTarget) -> MotionEasing {
        guard let motion = clip.motion else { return .linear }
        if case .keyframe(let index) = target, motion.keyframes.indices.contains(index) {
            return motion.keyframes[index].ease.easing
        }
        return motion.ease.easing
    }

    func setPanZoomEasing(_ easing: MotionEasing) {
        guard let session = panZoom else { return }
        editPanZoom { _, motion, _, _ in
            guard motion != nil else { return }
            if case .keyframe(let index) = session.target, motion?.keyframes.indices.contains(index) == true {
                motion?.keyframes[index].ease = EasingSpan(easing: easing)
            } else {
                motion?.ease = EasingSpan(easing: easing)
            }
        }
    }

    /// Sets the part of the clip the movement takes, as fractions of its
    /// length. Extra positions stay inside it.
    func setPanZoomWindow(start newStart: Double, end newEnd: Double) {
        editPanZoom { _, motion, _, _ in
            guard var current = motion else { return }
            let gap = ClipMotion.positionTolerance * 2
            var low = min(max(newStart, 0), 0.99)
            var high = min(max(newEnd, 0.01), 1)
            if let first = current.keyframes.first { low = min(low, first.position - gap) }
            if let last = current.keyframes.last { high = max(high, last.position + gap) }
            low = max(low, 0)
            high = min(max(high, low + 0.01), 1)
            current.moveStart = low
            current.moveEnd = high
            motion = current
        }
    }

    /// Exchanges the Start and End positions.
    func swapPanZoomEnds() {
        editPanZoom { start, motion, _, clip in
            guard clip.motion != nil else { return }
            let settings = clip.motionPath.swappingEnds.settingsKeepingStops
            start = settings.start
            motion = settings.motion
        }
        Haptics.tap()
    }

    /// Plays the whole movement backwards.
    func reversePanZoom() {
        editPanZoom { start, motion, _, clip in
            guard clip.motion != nil else { return }
            let settings = clip.motionPath.reversed.settingsKeepingStops
            start = settings.start
            motion = settings.motion
        }
        panZoom?.target = .start
        showPanZoomTarget()
        Haptics.tap()
    }

    func applyPanZoomPreset(_ preset: PanZoomPreset) {
        editPanZoom { start, motion, geometry, clip in
            let settings = preset.settings(geometry: geometry, clipSeconds: clip.duration.seconds)
            start = settings.start
            motion = settings.motion
        }
        panZoom?.target = .start
        showPanZoomTarget()
        Haptics.tap()
    }

    func copyPanZoom() {
        guard let clip = panZoomClip ?? selectedClip else { return }
        copiedPanZoom = PanZoomSettings(start: clip.framing.box, motion: clip.motion)
        Haptics.tap()
    }

    /// Gives the clip the copied Pan & Zoom, fitted to its own shape.
    func pastePanZoom() {
        guard let copied = copiedPanZoom else { return }
        editPanZoom { start, motion, _, _ in
            start = copied.start
            motion = copied.motion
        }
        panZoom?.target = .start
        showPanZoomTarget()
        Haptics.tap()
    }

    /// Adds an extra position at the playhead, holding the framing the
    /// picture already has there, so nothing moves until it is changed.
    func addPanZoomKeyframe() {
        guard panZoom != nil, let clip = panZoomClip,
              let index = project.timeline.index(ofClip: clip.id) else { return }
        let offset = playhead - project.timeline.startTime(ofClipAt: index)
        let position = clip.motionProgress(atTimelineOffset: offset)
        var added: Int?
        var full = false
        editPanZoom { start, motion, _, _ in
            let current = motion ?? ClipMotion(endZoom: start.zoom, endOffsetX: start.offsetX, endOffsetY: start.offsetY)
            guard current.keyframes.count < ClipMotion.mostKeyframes else {
                full = true
                return
            }
            var path = MotionPath(start: start, motion: current)
            guard let stop = path.insertStop(at: position) else { return }
            let settings = path.settingsKeepingStops
            start = settings.start
            motion = settings.motion
            added = stop - 1
        }
        if let added {
            panZoom?.target = .keyframe(added)
            Haptics.tap()
        } else {
            errorMessage = full
                ? "This clip already has \(ClipMotion.mostKeyframes) extra positions, which is the most it can hold."
                : "Move the playhead to a moment inside the movement, away from its start, its end and the other positions, then add a position there."
            Haptics.warning()
        }
    }

    /// Removes the extra position on show. The movement then runs straight
    /// from the position before it to the one after.
    func removePanZoomKeyframe() {
        guard let session = panZoom, case .keyframe(let index) = session.target else { return }
        editPanZoom { _, motion, _, _ in
            guard var current = motion, current.keyframes.indices.contains(index) else { return }
            current.keyframes.remove(at: index)
            if index == 0 {
                current.ease = EasingSpan(easing: current.ease.easing)
            } else {
                current.keyframes[index - 1].ease = EasingSpan(easing: current.keyframes[index - 1].ease.easing)
            }
            motion = current
        }
        panZoom?.target = .start
        showPanZoomTarget()
        Haptics.tap()
    }

    /// Adds a copy of the extra position on show, half-way to the next one,
    /// so the picture holds still between the two.
    func duplicatePanZoomKeyframe() {
        guard let session = panZoom, case .keyframe(let index) = session.target else { return }
        var added: Int?
        editPanZoom { _, motion, _, _ in
            guard var current = motion, current.keyframes.indices.contains(index),
                  current.keyframes.count < ClipMotion.mostKeyframes else { return }
            let original = current.keyframes[index]
            let next = index + 1 < current.keyframes.count ? current.keyframes[index + 1].position : current.moveEnd
            guard next - original.position > ClipMotion.positionTolerance * 4 else { return }
            let copy = MotionKeyframe(
                position: (original.position + next) / 2, box: original.box,
                ease: EasingSpan(easing: original.ease.easing)
            )
            current.keyframes[index].ease = EasingSpan(easing: original.ease.easing)
            current.keyframes.insert(copy, at: index + 1)
            motion = current
            added = index + 1
        }
        if let added {
            panZoom?.target = .keyframe(added)
            showPanZoomTarget()
            Haptics.tap()
        } else {
            Haptics.warning()
        }
    }

    /// Moves the extra position on show to another moment of the clip,
    /// between its neighbours.
    func setPanZoomKeyframePosition(_ position: Double) {
        guard let session = panZoom, case .keyframe(let index) = session.target else { return }
        editPanZoom { _, motion, _, _ in
            guard var current = motion, current.keyframes.indices.contains(index) else { return }
            let gap = ClipMotion.positionTolerance * 2
            let low = (index > 0 ? current.keyframes[index - 1].position : current.moveStart) + gap
            let high = (index + 1 < current.keyframes.count ? current.keyframes[index + 1].position : current.moveEnd) - gap
            guard high >= low else { return }
            current.keyframes[index].position = min(max(position, low), high)
            motion = current
        }
        showPanZoomTarget()
    }

    // MARK: Still frames and playing backwards

    /// Whether the playhead is on this clip, so its frame there can be held.
    func playheadIsOn(_ clip: Clip) -> Bool {
        guard let index = project.timeline.clipIndex(containing: playhead) else { return false }
        return project.timeline.clips[index].id == clip.id
    }

    /// Holds the frame under the playhead as a two-second still.
    func freezeFrameAtPlayhead() {
        pause()
        var time = playhead.snapped(toFrameRate: project.frameRate)
        // Snapping to a frame must not step onto the next clip.
        if let index = project.timeline.clipIndex(containing: playhead) {
            let start = project.timeline.startTime(ofClipAt: index)
            let last = start + project.timeline.clips[index].duration - MediaTime(ticks: 1)
            time = time.clamped(start, max(start, last))
        }
        var still: UUID?
        let changed = apply { timeline in
            still = try TimelineEditor.freezeFrame(at: time, in: &timeline)
        }
        if changed, let still {
            selection = .clip(still)
            Haptics.success()
        }
    }

    /// Starts `toggleReverse` so that closing the editor can stop it.
    func startReverse(clipID: UUID) {
        guard reverseTask == nil else { return }
        reverseTask = Task { [weak self] in
            await self?.toggleReverse(clipID: clipID)
            self?.reverseTask = nil
        }
    }

    /// Turns a clip to play backwards, or forwards again if it already does.
    /// Playing backwards needs a new copy of that part of the video to be
    /// written, which takes a moment.
    func toggleReverse(clipID: UUID) async {
        guard let clip = project.timeline.clips.first(where: { $0.id == clipID }), !isImporting else { return }
        endInteractiveEdit()
        pause()
        if clip.isReversed {
            if apply({ try TimelineEditor.undoReverse(clipID: clipID, in: &$0) }) {
                Haptics.success()
            }
            return
        }
        guard !clip.isFreezeFrame else {
            errorMessage = TimelineEditError.stillFrame.localizedDescription
            return
        }
        guard clip.sourceDuration <= Clip.longestReverse else {
            errorMessage = TimelineEditError.tooLongToReverse.localizedDescription
            return
        }
        guard let item = project.mediaItem(for: clip) else { return }
        isImporting = true
        importStatus = "Turning the clip round…"
        defer { isImporting = false }
        let id = UUID()
        let fileName = "\(id.uuidString).mov"
        let output = mediaDirectory.appendingPathComponent(fileName)
        // Written outside the project, and moved in only when it is whole:
        // a copy cut short by the app closing leaves nothing in the project.
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("reverse-\(fileName)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        do {
            try await VideoReverser.reverse(
                sourceURL: mediaDirectory.appendingPathComponent(item.fileName),
                range: CMTimeRange(start: clip.sourceStart.cmTime, duration: clip.sourceDuration.cmTime),
                to: scratch
            ) { [weak self] fraction in
                Task { @MainActor in
                    self?.importStatus = "Turning the clip round… \(Int((fraction * 100).rounded()))%"
                }
            }
            try Task.checkCancellation()
            try FileManager.default.moveItem(at: scratch, to: output)
            let name = "\(item.originalName) (backwards)"
            let info = try await MediaImporter.inspect(url: output, displayName: name)
            let reversed = MediaItem(
                id: id, fileName: fileName, originalName: name, duration: info.duration,
                pixelWidth: info.pixelWidth, pixelHeight: info.pixelHeight, hasAudio: info.hasAudio, kind: .video
            )
            project.media.append(reversed)
            if apply({ try TimelineEditor.applyReverse(clipID: clipID, reversed: reversed, in: &$0) }) {
                Haptics.success()
            } else {
                project.media.removeAll { $0.id == id }
                try? FileManager.default.removeItem(at: output)
            }
        } catch is CancellationError {
            try? FileManager.default.removeItem(at: output)
        } catch {
            try? FileManager.default.removeItem(at: output)
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Transitions on a join

    /// Moves the playhead to the join before a clip, so the transition
    /// there is what the preview shows.
    func showJoin(beforeClip id: UUID) {
        guard let index = project.timeline.index(ofClip: id) else { return }
        pause()
        scrub(to: project.timeline.startTime(ofClipAt: index))
    }

    /// Applies a transition while its sheet is open.
    func updateTransitionDraft(clipID: UUID, transition: ClipTransition?) {
        updateInteractiveEdit(refreshPreview: true) { working, _ in
            try TimelineEditor.setTransition(clipID: clipID, transition: transition, in: &working)
        }
    }

    /// Puts one transition on every join, or removes them all.
    func setTransitionOnEveryJoin(_ transition: ClipTransition?) {
        apply { try TimelineEditor.setTransitionOnEveryJoin(transition, in: &$0) }
    }

    /// The file behind a piece of media, and how long it is.
    func mediaFile(id: UUID) -> (url: URL, duration: MediaTime, hasAudio: Bool)? {
        guard let item = project.mediaItem(id: id) else { return nil }
        return (mediaDirectory.appendingPathComponent(item.fileName), item.duration, item.hasAudio)
    }

    /// Whether the clip has a clip before it, and so can have a transition.
    func canHaveTransition(_ clip: Clip) -> Bool {
        (project.timeline.index(ofClip: clip.id) ?? 0) > 0
    }

    /// Shows or hides the guide lines over the preview. Not an edit to the
    /// video, so it is not part of undo.
    func setGuide(_ guide: SafeGuide) {
        project.guide = guide
        persist()
    }

    // MARK: Voice-over

    func toggleVoiceOver() {
        if isRecordingVoice {
            finishVoiceOver()
        } else {
            Task { await startVoiceOver() }
        }
    }

    /// Starts recording the microphone while the video plays silently from
    /// the playhead, so the words can be timed to the picture.
    private func startVoiceOver() async {
        guard hasClips, !isRecordingVoice, !isImporting else { return }
        endInteractiveEdit()
        pause()
        guard playhead < duration - MediaTime(seconds: 0.3) else {
            errorMessage = "The playhead is at the end. Move it to where the voice-over should begin."
            return
        }
        guard await VoiceRecorder.requestPermission() else {
            errorMessage = "Nirvaish Studio is not allowed to use the microphone. Allow it in Settings, under Privacy & Security, Microphone."
            return
        }
        guard !isRecordingVoice else { return }
        let recorder = VoiceRecorder()
        recorder.onStopped = { [weak self] in
            self?.finishVoiceOver()
        }
        do {
            try recorder.start()
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        voiceRecorder = recorder
        voiceStart = playhead
        isRecordingVoice = true
        // Silent, so the speaker is not recorded along with the voice.
        player.isMuted = true
        player.play()
        isPlaying = true
        Haptics.tap()
    }

    /// Stops recording and puts the recording on an audio row where it began.
    func finishVoiceOver() {
        guard isRecordingVoice, let recorder = voiceRecorder else { return }
        isRecordingVoice = false
        voiceRecorder = nil
        pause()
        player.isMuted = false
        guard let url = recorder.stop() else { return }
        let start = voiceStart
        isImporting = true
        importStatus = "Adding the recording…"
        Task {
            defer {
                isImporting = false
                try? FileManager.default.removeItem(at: url)
            }
            do {
                let number = project.media.filter { $0.kind == .audio }.count + 1
                let media = try await MediaImporter.importAudio(
                    at: url, originalName: "Voice-over \(number)", into: mediaDirectory
                )
                project.media.append(media)
                var newID: UUID?
                let changed = apply { timeline in
                    let id = try TimelineEditor.addAudio(media: media, at: start, in: &timeline)
                    // Marked as voice, so music can be set to make room for it.
                    try TimelineEditor.setAudioRole(id: id, role: .voice, in: &timeline)
                    newID = id
                }
                if changed, let newID {
                    selection = .audio(newID)
                    Haptics.success()
                }
            } catch {
                errorMessage = "The recording could not be added. \(error.localizedDescription)"
            }
        }
    }

    private func discardVoiceOver() {
        guard let recorder = voiceRecorder else { return }
        isRecordingVoice = false
        voiceRecorder = nil
        player.isMuted = false
        if let url = recorder.stop() {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Replaces an overlay's look while its editor is open.
    func updateOverlayDraft(_ overlay: Overlay) {
        updateInteractiveEdit(refreshPreview: true) { working, snapshot in
            guard let original = snapshot.overlays.first(where: { $0.id == overlay.id }) else { return }
            guard original.isAnimated else {
                try TimelineEditor.updateOverlay(overlay, in: &working)
                return
            }
            // Text, colours and layer settings apply to the whole overlay;
            // position, size, angle and opacity become a keyframe at the
            // playhead.
            let local = self.localTime(in: original)
            var item = overlay
            item.baseState = original.baseState
            item.keyframes = original.keyframes
            try TimelineEditor.updateOverlay(item, in: &working)
            if overlay.baseState != original.state(at: local) {
                try TimelineEditor.setKeyframe(overlayID: overlay.id, at: local, state: overlay.baseState, in: &working)
            }
        }
    }

    // MARK: Import

    func importPicked(_ items: [PhotosPickerItem], kind: ImportKind) async {
        guard !items.isEmpty, !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        var imported: [MediaItem] = []
        var problems: [String] = []
        let noun = kind == .image || kind == .photoClip ? "photo" : "video"
        for (index, item) in items.enumerated() {
            importStatus = "Adding \(noun) \(index + 1) of \(items.count)…"
            do {
                switch kind {
                case .video, .videoOnTop:
                    guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                        problems.append("One video could not be loaded from Photos.")
                        continue
                    }
                    defer { try? FileManager.default.removeItem(at: movie.url) }
                    imported.append(try await MediaImporter.importVideo(
                        at: movie.url,
                        originalName: "Video \(project.media.count + imported.count + 1)",
                        into: mediaDirectory
                    ))
                case .image:
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        problems.append("One photo could not be loaded from Photos.")
                        continue
                    }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let temporary = FileManager.default.temporaryDirectory
                        .appendingPathComponent("picked-\(UUID().uuidString).\(ext)")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    imported.append(try await MediaImporter.importImage(
                        at: temporary,
                        originalName: "Photo \(project.media.count + imported.count + 1)",
                        into: mediaDirectory
                    ))
                case .photoClip:
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        problems.append("One photo could not be loaded from Photos.")
                        continue
                    }
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let temporary = FileManager.default.temporaryDirectory
                        .appendingPathComponent("picked-\(UUID().uuidString).\(ext)")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    imported.append(try await importPhotoAsClip(
                        at: temporary, name: "Photo \(project.media.count + imported.count + 1)"
                    ))
                case .audio:
                    continue
                }
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        finishImport(imported, kind: kind, problems: problems)
    }

    func importFiles(_ urls: [URL], kind: ImportKind) async {
        guard !urls.isEmpty, !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        var imported: [MediaItem] = []
        var problems: [String] = []
        for (index, url) in urls.enumerated() {
            importStatus = "Adding file \(index + 1) of \(urls.count)…"
            do {
                let name = url.lastPathComponent
                switch kind {
                case .video, .videoOnTop:
                    imported.append(try await MediaImporter.importVideo(at: url, originalName: name, into: mediaDirectory))
                case .image:
                    imported.append(try await MediaImporter.importImage(at: url, originalName: name, into: mediaDirectory))
                case .photoClip:
                    imported.append(try await importPhotoAsClip(at: url, name: name))
                case .audio:
                    imported.append(try await MediaImporter.importAudio(at: url, originalName: name, into: mediaDirectory))
                }
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        finishImport(imported, kind: kind, problems: problems)
    }

    /// A photo cannot sit on the main row as it is: the row plays video. So
    /// a very short video of the photo is written, and the clip holds its
    /// one picture for as long as it is asked to, like a still frame.
    private func importPhotoAsClip(at url: URL, name: String) async throws -> MediaItem {
        let movie = FileManager.default.temporaryDirectory
            .appendingPathComponent("photo-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: movie) }
        let reachable = url.startAccessingSecurityScopedResource()
        defer { if reachable { url.stopAccessingSecurityScopedResource() } }
        try await StillMovieWriter.write(imageAt: url, to: movie)
        return try await MediaImporter.importVideo(at: movie, originalName: name, into: mediaDirectory)
    }

    private func finishImport(_ imported: [MediaItem], kind: ImportKind, problems: [String]) {
        if !imported.isEmpty {
            let wasEmpty = project.timeline.clips.isEmpty
            project.media.append(contentsOf: imported)
            var newSelection: EditorSelection?
            let at = playhead
            let changed = apply { timeline in
                for media in imported {
                    switch kind {
                    case .video:
                        var clip = TimelineEditor.makeClip(for: media)
                        if let preset = self.project.preset {
                            // A preset gives each new video its look and the
                            // transition from the one before; both stay editable.
                            clip.look = preset.look
                            if !timeline.clips.isEmpty, let kind = preset.transition {
                                clip.transitionIn = ClipTransition(kind: kind, duration: ClipTransition.defaultDuration)
                            }
                        }
                        try TimelineEditor.append(clip, to: &timeline)
                        newSelection = .clip(clip.id)
                    case .photoClip:
                        let clip = TimelineEditor.makePhotoClip(for: media)
                        try TimelineEditor.append(clip, to: &timeline)
                        newSelection = .clip(clip.id)
                    case .image:
                        newSelection = .overlay(try TimelineEditor.addOverlay(
                            .image(mediaID: media.id), at: at, size: Overlay.defaultImageSize, in: &timeline
                        ))
                    case .audio:
                        newSelection = .audio(try TimelineEditor.addAudio(media: media, at: at, in: &timeline))
                    case .videoOnTop:
                        newSelection = .overlay(try TimelineEditor.addVideoOverlay(media: media, at: at, in: &timeline))
                    }
                }
            }
            if changed {
                selection = newSelection
                if wasEmpty {
                    updateProjectThumbnail()
                }
                Haptics.success()
            }
        }
        if !problems.isEmpty {
            errorMessage = problems.joined(separator: "\n")
        }
    }

    // MARK: Saving

    private func persist() {
        project.modifiedAt = Date()
        do {
            try store.save(project)
        } catch {
            errorMessage = "The project could not be saved. \(error.localizedDescription)"
        }
    }

    /// Deletes copies of files that nothing on the timeline uses any more.
    /// Only called when the editor closes, because until then Undo may bring
    /// an item back.
    private func pruneUnusedMedia() -> Bool {
        var used = Set(project.timeline.clips.map(\.mediaID))
        used.formUnion(project.timeline.audioClips.map(\.mediaID))
        used.formUnion(project.timeline.overlays.compactMap(\.mediaID))
        // The originals of clips that play backwards, so they can be turned
        // to play forwards again.
        used.formUnion(project.timeline.clips.compactMap { $0.reversedFrom?.mediaID })
        let unused = project.media.filter { !used.contains($0.id) }
        guard !unused.isEmpty else { return false }
        for item in unused where MediaItem.isSafeFileName(item.fileName) {
            try? FileManager.default.removeItem(at: mediaDirectory.appendingPathComponent(item.fileName))
        }
        project.media.removeAll { !used.contains($0.id) }
        history = EditHistory()
        return true
    }

    private func updateProjectThumbnail() {
        let store = self.store
        let projectID = project.id
        let destination = store.thumbnailURL(for: projectID)
        guard let first = project.timeline.clips.first, let url = mediaURL(for: first) else {
            try? FileManager.default.removeItem(at: destination)
            store.noteThumbnailChanged()
            return
        }
        let seconds = first.sourceStart.seconds
        Task {
            guard let image = await ThumbnailProvider.shared.image(for: url, atSeconds: seconds, maxDimension: 480),
                  let data = image.jpegData(compressionQuality: 0.8) else { return }
            try? data.write(to: destination, options: .atomic)
            store.noteThumbnailChanged()
        }
    }
}
