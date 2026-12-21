import AVFoundation
import Observation
import PhotosUI
import SwiftUI
import UIKit

enum TrimEdge {
    case leading
    case trailing
}

/// State and actions of one open project: the timeline, undo history,
/// playback, imports and autosave.
@MainActor
@Observable
final class EditorViewModel {
    private(set) var project: Project
    private(set) var playhead: MediaTime = .zero
    private(set) var isPlaying = false
    var selectedClipID: UUID?
    /// Timeline zoom: how many points one second occupies.
    var pixelsPerSecond: CGFloat = 60
    var errorMessage: String?
    /// Why the preview cannot be shown, if it cannot.
    private(set) var previewError: String?
    private(set) var isImporting = false
    private(set) var importStatus = ""
    private(set) var history = EditHistory()

    let player = AVPlayer()

    static let zoomRange: ClosedRange<CGFloat> = 8...400

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    @ObservationIgnored private var trimSnapshot: Timeline?
    @ObservationIgnored private var isSeekInFlight = false
    @ObservationIgnored private var pendingSeek: CMTime?

    init(project: Project, store: ProjectStore) {
        var project = project
        let dropped = TimelineEditor.sanitize(&project.timeline, media: project.media)
        self.project = project
        self.store = store
        player.actionAtItemEnd = .pause
        if dropped > 0 {
            errorMessage = "\(dropped) clip(s) pointed at videos that are no longer in this project and were removed."
            try? store.save(project)
        }
    }

    // MARK: Derived values

    var duration: MediaTime { project.timeline.duration }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var mediaDirectory: URL { store.mediaDirectory(for: project.id) }

    var selectedClip: Clip? {
        guard let id = selectedClipID else { return nil }
        return project.timeline.clips.first { $0.id == id }
    }

    var selectedClipIndex: Int? {
        guard let id = selectedClipID else { return nil }
        return project.timeline.index(ofClip: id)
    }

    func mediaURL(for clip: Clip) -> URL? {
        guard let item = project.mediaItem(for: clip) else { return nil }
        return mediaDirectory.appendingPathComponent(item.fileName)
    }

    // MARK: Lifecycle

    /// Called when the editor appears.
    func activate() {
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
        pause()
        rebuildTask?.cancel()
        if let observer = timeObserver {
            player.removeTimeObserver(observer)
            timeObserver = nil
        }
        player.replaceCurrentItem(with: nil)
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

    private func playerTick(_ time: CMTime) {
        let playing = player.rate != 0
        if playing {
            playhead = MediaTime(time).clamped(.zero, duration)
        }
        if isPlaying != playing {
            isPlaying = playing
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

    /// Rebuilds what the player shows after the timeline changed.
    private func rebuildPlayerItem() {
        rebuildTask?.cancel()
        let snapshot = project
        let directory = mediaDirectory
        let size = snapshot.canvas.renderSize(shortSide: 720)
        rebuildTask = Task { [weak self] in
            do {
                let built = try await CompositionBuilder.build(
                    project: snapshot,
                    mediaDirectory: directory,
                    renderSize: size,
                    frameRate: snapshot.frameRate
                )
                guard !Task.isCancelled, let self else { return }
                let item = AVPlayerItem(asset: built.asset)
                item.videoComposition = built.videoComposition
                item.audioMix = built.audioMix
                self.player.replaceCurrentItem(with: item)
                self.previewError = nil
                self.isSeekInFlight = false
                self.pendingSeek = nil
                self.playhead = self.playhead.clamped(.zero, self.duration)
                self.requestSeek(self.playhead.cmTime)
            } catch is CancellationError {
                return
            } catch CompositionError.emptyTimeline {
                guard !Task.isCancelled, let self else { return }
                self.player.replaceCurrentItem(with: nil)
                self.previewError = nil
                self.playhead = .zero
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.player.replaceCurrentItem(with: nil)
                self.previewError = error.localizedDescription
            }
        }
    }

    // MARK: Editing

    /// Runs one edit. If it changes the timeline, the previous state goes on
    /// the undo stack, the project is saved and the preview is rebuilt.
    @discardableResult
    private func apply(_ edit: (inout Timeline) throws -> Void) -> Bool {
        let before = project.timeline
        var working = before
        do {
            try edit(&working)
        } catch {
            errorMessage = error.localizedDescription
            Haptics.warning()
            return false
        }
        guard working != before else { return false }
        history.record(before)
        project.timeline = working
        timelineDidChange()
        return true
    }

    private func timelineDidChange() {
        if let id = selectedClipID, project.timeline.index(ofClip: id) == nil {
            selectedClipID = nil
        }
        playhead = playhead.clamped(.zero, duration)
        persist()
        rebuildPlayerItem()
    }

    func splitAtPlayhead() {
        pause()
        let time = playhead.snapped(toFrameRate: project.frameRate)
        var newSelection: UUID?
        let changed = apply { timeline in
            newSelection = try TimelineEditor.split(at: time, in: &timeline).second
        }
        if changed {
            selectedClipID = newSelection
            Haptics.tap()
        }
    }

    func deleteSelected() {
        guard let id = selectedClipID else { return }
        pause()
        if apply({ try TimelineEditor.remove(clipID: id, from: &$0) }) {
            Haptics.tap()
        }
    }

    func duplicateSelected() {
        guard let id = selectedClipID else { return }
        pause()
        var copyID: UUID?
        if apply({ copyID = try TimelineEditor.duplicate(clipID: id, in: &$0) }) {
            selectedClipID = copyID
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

    func undo() {
        pause()
        guard let previous = history.undo(current: project.timeline) else { return }
        project.timeline = previous
        timelineDidChange()
        Haptics.tap()
    }

    func redo() {
        pause()
        guard let next = history.redo(current: project.timeline) else { return }
        project.timeline = next
        timelineDidChange()
        Haptics.tap()
    }

    // MARK: Trimming by dragging a clip edge

    func beginTrim() {
        pause()
        trimSnapshot = project.timeline
    }

    /// `deltaSeconds` is how far the finger has moved since the drag began,
    /// converted to time. Positive is to the right.
    func updateTrim(clipID: UUID, edge: TrimEdge, deltaSeconds: Double) {
        guard let snapshot = trimSnapshot else { return }
        guard let clip = snapshot.clips.first(where: { $0.id == clipID }),
              let item = project.mediaItem(for: clip) else { return }
        var working = snapshot
        let delta = MediaTime(seconds: deltaSeconds).snapped(toFrameRateSigned: project.frameRate)
        do {
            switch edge {
            case .leading:
                try TimelineEditor.trimLeading(clipID: clipID, by: delta, in: &working)
            case .trailing:
                try TimelineEditor.trimTrailing(clipID: clipID, by: delta, mediaDuration: item.duration, in: &working)
            }
        } catch {
            return
        }
        if working != project.timeline {
            project.timeline = working
        }
    }

    func endTrim() {
        guard let snapshot = trimSnapshot else { return }
        trimSnapshot = nil
        guard project.timeline != snapshot else { return }
        history.record(snapshot)
        timelineDidChange()
        Haptics.tap()
    }

    // MARK: Import

    func importPicked(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty, !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        var imported: [MediaItem] = []
        var problems: [String] = []
        for (index, item) in items.enumerated() {
            importStatus = "Adding video \(index + 1) of \(items.count)…"
            do {
                guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                    problems.append("One item could not be loaded from Photos.")
                    continue
                }
                defer { try? FileManager.default.removeItem(at: movie.url) }
                let media = try await MediaImporter.importVideo(
                    at: movie.url,
                    originalName: "Video \(project.media.count + imported.count + 1)",
                    into: mediaDirectory
                )
                imported.append(media)
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        finishImport(imported, problems: problems)
    }

    func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty, !isImporting else { return }
        isImporting = true
        defer { isImporting = false }
        var imported: [MediaItem] = []
        var problems: [String] = []
        for (index, url) in urls.enumerated() {
            importStatus = "Adding video \(index + 1) of \(urls.count)…"
            do {
                let media = try await MediaImporter.importVideo(
                    at: url,
                    originalName: url.lastPathComponent,
                    into: mediaDirectory
                )
                imported.append(media)
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        finishImport(imported, problems: problems)
    }

    private func finishImport(_ imported: [MediaItem], problems: [String]) {
        if !imported.isEmpty {
            let wasEmpty = project.timeline.clips.isEmpty
            project.media.append(contentsOf: imported)
            var lastClipID: UUID?
            apply { timeline in
                for media in imported {
                    let clip = TimelineEditor.makeClip(for: media)
                    try TimelineEditor.append(clip, to: &timeline)
                    lastClipID = clip.id
                }
            }
            selectedClipID = lastClipID
            if wasEmpty {
                updateProjectThumbnail()
            }
            Haptics.success()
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

    /// Deletes copies of videos that no clip uses any more. Only called when
    /// the editor closes, because until then Undo may bring a clip back.
    private func pruneUnusedMedia() -> Bool {
        let used = Set(project.timeline.clips.map(\.mediaID))
        let unused = project.media.filter { !used.contains($0.id) }
        guard !unused.isEmpty else { return false }
        for item in unused {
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

private extension MediaTime {
    /// Like `snapped(toFrameRate:)` but keeps the sign, for drag distances.
    func snapped(toFrameRateSigned fps: Int) -> MediaTime {
        if ticks >= 0 { return snapped(toFrameRate: fps) }
        let positive = MediaTime(ticks: -ticks).snapped(toFrameRate: fps)
        return MediaTime(ticks: -positive.ticks)
    }
}
