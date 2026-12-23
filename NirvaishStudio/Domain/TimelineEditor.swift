import Foundation

enum TimelineEditError: LocalizedError, Equatable {
    case rowLocked
    case clipNotFound
    case noClipAtPlayhead
    case tooCloseToEdge
    case invalidClip
    case invalidIndex
    case emptyTimeline
    case itemNotFound
    case insideTransition
    case noClipBefore
    case speedChanged
    case noSound
    case nothingLeft
    case stillFrame
    case speedRamped
    case tooLongToReverse

    var errorDescription: String? {
        switch self {
        case .rowLocked: return "That row is locked. Unlock it with the button at its left end to change it."
        case .clipNotFound: return "That clip is no longer on the timeline."
        case .noClipAtPlayhead: return "Move the playhead over a clip first."
        case .tooCloseToEdge: return "The playhead is too close to the edge of the clip to split there."
        case .invalidClip: return "That clip has no playable length."
        case .invalidIndex: return "The clip cannot be moved there."
        case .emptyTimeline: return "Add a video first. Text, photos and audio sit on top of the video."
        case .itemNotFound: return "That item is no longer on the timeline."
        case .insideTransition: return "The playhead is inside a transition. Move it clear of the transition to split."
        case .noClipBefore: return "The first clip has nothing before it to make a transition from."
        case .speedChanged: return "Set the clip back to normal speed first. Sound can only be separated from a clip at normal speed."
        case .noSound: return "That clip has no sound to work with."
        case .nothingLeft: return "Nothing would be left of the clip."
        case .stillFrame: return "That clip is a still frame, so this does not apply to it."
        case .speedRamped: return "Remove the clip's change of speed first."
        case .tooLongToReverse: return "Playing backwards works on up to ten minutes of video at a time. Split the clip into shorter parts first."
        }
    }
}

enum TrimEdge: Sendable {
    case leading
    case trailing
}

/// Every edit to the timeline goes through these functions, so the rules that
/// keep a timeline valid (no negative or zero durations, ranges inside the
/// source) live in one place and can be unit-tested without any UI.
enum TimelineEditor {
    /// Shortest clip an edit may leave behind.
    static let minimumClipDuration = MediaTime(seconds: 0.1)

    static func makeClip(for media: MediaItem) -> Clip {
        Clip(mediaID: media.id, sourceStart: .zero, duration: media.duration)
    }

    /// A photo on the main row: a still of the short video written from it,
    /// four seconds long to begin with.
    static func makePhotoClip(for media: MediaItem) -> Clip {
        var clip = Clip(mediaID: media.id, sourceStart: .zero, duration: Clip.defaultPhoto)
        clip.isFreezeFrame = true
        return clip
    }

    static func append(_ clip: Clip, to timeline: inout Timeline) throws {
        try insert(clip, at: timeline.clips.count, in: &timeline)
    }

    static func insert(_ clip: Clip, at index: Int, in timeline: inout Timeline) throws {
        guard clip.duration > .zero, clip.sourceStart >= .zero else { throw TimelineEditError.invalidClip }
        guard index >= 0, index <= timeline.clips.count else { throw TimelineEditError.invalidIndex }
        timeline.clips.insert(clip, at: index)
    }

    /// Removes a clip; later clips close the gap (ripple delete).
    @discardableResult
    static func remove(clipID: UUID, from timeline: inout Timeline) throws -> Clip {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        return timeline.clips.remove(at: index)
    }

    /// Inserts a copy right after the original and returns the copy's id.
    @discardableResult
    static func duplicate(clipID: UUID, in timeline: inout Timeline) throws -> UUID {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var copy = timeline.clips[index]
        copy.id = UUID()
        copy.transitionIn = nil
        timeline.clips.insert(copy, at: index + 1)
        return copy.id
    }

    static func move(clipID: UUID, toIndex newIndex: Int, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        guard newIndex >= 0, newIndex < timeline.clips.count else { throw TimelineEditError.invalidIndex }
        guard newIndex != index else { return }
        let clip = timeline.clips.remove(at: index)
        timeline.clips.insert(clip, at: newIndex)
    }

    /// Which side of the playhead a cut throws away.
    enum CutSide { case before, after }

    /// Cuts the clip under `time` and removes the part of it before or after
    /// that moment. Later clips close the gap. Returns the id of what is kept.
    @discardableResult
    static func removePart(_ side: CutSide, of time: MediaTime, in timeline: inout Timeline) throws -> UUID {
        let halves = try split(at: time, in: &timeline)
        switch side {
        case .before:
            try remove(clipID: halves.first, from: &timeline)
            return halves.second
        case .after:
            try remove(clipID: halves.second, from: &timeline)
            return halves.first
        }
    }

    /// Cuts the clip under `time` in two. Returns the ids of the two halves.
    @discardableResult
    static func split(at time: MediaTime, in timeline: inout Timeline) throws -> (first: UUID, second: UUID) {
        guard let index = timeline.clipIndex(containing: time) else { throw TimelineEditError.noClipAtPlayhead }
        let clip = timeline.clips[index]
        let offset = time - timeline.startTime(ofClipAt: index)
        guard offset >= minimumClipDuration, clip.duration - offset >= minimumClipDuration else {
            throw TimelineEditError.tooCloseToEdge
        }
        // A cut inside a transition would leave a piece shorter than the
        // transition it is part of.
        let leadingOverlap = timeline.overlap(beforeClipAt: index)
        let trailingOverlap = timeline.overlap(beforeClipAt: index + 1)
        guard offset >= leadingOverlap + leadingOverlap,
              clip.duration - offset >= trailingOverlap + trailingOverlap else {
            throw TimelineEditError.insideTransition
        }
        var first = clip
        first.duration = offset
        var second = clip
        second.id = UUID()
        second.sourceStart = clip.sourceStart + clip.sourceOffset(atTimelineOffset: offset)
        second.duration = clip.duration - offset
        second.transitionIn = nil
        if let ramp = clip.speedRamp, !clip.isFreezeFrame {
            // Each half keeps its part of the shape, and the average speed
            // that part really has.
            let source = clip.sourceDuration
            let used = second.sourceStart - clip.sourceStart
            let fraction = source > .zero ? Double(used.ticks) / Double(source.ticks) : 0.5
            first.speedRamp = ramp.resampled(from: 0, to: fraction)
            second.speedRamp = ramp.resampled(from: fraction, to: 1)
            first.speed = max(used.seconds / first.duration.seconds, 0.01)
            second.speed = max((source - used).seconds / second.duration.seconds, 0.01)
        }
        if clip.motion != nil {
            // Each half keeps its part of the Pan & Zoom move, so the
            // picture is exactly where it was at every moment.
            let halves = clip.motionPath.split(at: clip.motionProgress(atTimelineOffset: offset))
            first.framing.box = halves.first.settings.start
            first.motion = halves.first.settings.motion
            second.framing.box = halves.second.settings.start
            second.motion = halves.second.settings.motion
        }
        timeline.clips[index] = first
        timeline.clips.insert(second, at: index + 1)
        return (first.id, second.id)
    }

    /// Moves the clip's start within its source. A positive `delta` (in
    /// timeline time) trims the beginning off; a negative one restores it.
    /// The result is clamped so the clip never starts before the source does
    /// and never gets shorter than `minimumClipDuration`.
    static func trimLeading(clipID: UUID, by delta: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        if clip.isFreezeFrame {
            // A still has no source to reveal: only its length changes.
            let longer = MediaTime(ticks: -(max(.zero, Clip.longestFreeze - clip.duration)).ticks)
            let shorter = max(.zero, clip.duration - minimumClipDuration)
            clip.duration = clip.duration - delta.clamped(longer, shorter)
            timeline.clips[index] = clip
            return
        }
        let speed = max(clip.speed, 0.01)
        // The earliest start reveals all the source before the clip.
        let mostRestored = MediaTime(ticks: -clip.sourceStart.scaled(by: 1 / speed).ticks)
        let mostTrimmed = max(.zero, clip.duration - minimumClipDuration)
        let applied = delta.clamped(mostRestored, mostTrimmed)
        clip.sourceStart = max(.zero, clip.sourceStart + applied.scaled(by: speed))
        clip.duration = clip.duration - applied
        timeline.clips[index] = clip
    }

    /// Moves the clip's end within its source. A positive `delta` extends the
    /// clip; a negative one trims the end off. Clamped to the source length and
    /// to `minimumClipDuration`.
    static func trimTrailing(clipID: UUID, by delta: MediaTime, mediaDuration: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        let speed = max(clip.speed, 0.01)
        let shortest = min(minimumClipDuration, clip.duration)
        let longest = clip.isFreezeFrame
            ? max(shortest, Clip.longestFreeze)
            : max(shortest, (mediaDuration - clip.sourceStart).scaled(by: 1 / speed))
        clip.duration = (clip.duration + delta).clamped(shortest, longest)
        timeline.clips[index] = clip
    }

    /// Changes how fast a clip plays. It keeps showing the same part of the
    /// source, so its length on the timeline changes instead.
    static func setSpeed(clipID: UUID, speed: Double, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        guard !clip.isFreezeFrame else { return }
        let source = clip.sourceDuration
        var newSpeed = min(max(speed, Clip.speedRange.lowerBound), Clip.speedRange.upperBound)
        // Never so fast that the clip drops below the shortest allowed length.
        let fastest = source.seconds / minimumClipDuration.seconds
        if fastest > 0 { newSpeed = min(newSpeed, max(fastest, Clip.speedRange.lowerBound)) }
        clip.duration = max(MediaTime(ticks: 1), source.scaled(by: 1 / newSpeed))
        clip.speed = newSpeed
        timeline.clips[index] = clip
    }

    /// Sets or removes a change of speed across a clip. The clip keeps
    /// showing the same part of the source; its length on the timeline
    /// becomes what the speeds add up to. Removing it leaves the clip at the
    /// average speed it had.
    static func setSpeedRamp(clipID: UUID, ramp: SpeedRamp?, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        guard !clip.isFreezeFrame else { throw TimelineEditError.stillFrame }
        guard let ramp = ramp?.clamped() else {
            clip.speedRamp = nil
            timeline.clips[index] = clip
            return
        }
        let source = clip.sourceDuration
        let length = max(minimumClipDuration, source.scaled(by: 1 / ramp.averageSpeed))
        clip.speed = max(source.seconds / length.seconds, 0.01)
        clip.duration = length
        clip.speedRamp = ramp
        timeline.clips[index] = clip
    }

    /// Holds the frame under `time` as a still, two seconds long, placed
    /// where the playhead is. The clip is cut in two around it unless the
    /// playhead is at one of its ends. Returns the id of the still.
    @discardableResult
    static func freezeFrame(at time: MediaTime, in timeline: inout Timeline) throws -> UUID {
        guard let index = timeline.clipIndex(containing: time) else { throw TimelineEditError.noClipAtPlayhead }
        let clip = timeline.clips[index]
        let offset = time - timeline.startTime(ofClipAt: index)
        var still = clip
        still.id = UUID()
        still.isFreezeFrame = true
        still.sourceStart = clip.sourceStart + clip.sourceOffset(atTimelineOffset: offset)
        still.duration = Clip.defaultFreeze
        still.speed = 1
        still.speedRamp = nil
        still.transitionIn = nil
        // The still holds the framing the moving picture had at that moment.
        still.framing.box = clip.box(atTimelineOffset: offset)
        still.motion = nil
        var position = index + 1
        if offset < minimumClipDuration {
            position = index
            // The still takes over the clip's place, and so its transition.
            still.transitionIn = clip.transitionIn
            timeline.clips[index].transitionIn = nil
        } else if clip.duration - offset >= minimumClipDuration {
            _ = try split(at: time, in: &timeline)
        }
        timeline.clips.insert(still, at: position)
        return still.id
    }

    /// Points a clip at the backwards copy that was written of the part of
    /// the source it shows, remembering what it showed so it can be put back.
    static func applyReverse(clipID: UUID, reversed: MediaItem, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        guard !clip.isFreezeFrame else { throw TimelineEditError.stillFrame }
        guard reversed.duration > .zero else { throw TimelineEditError.invalidClip }
        clip.reversedFrom = ReverseOrigin(
            mediaID: clip.mediaID, sourceStart: clip.sourceStart, sourceDuration: clip.sourceDuration
        )
        clip.mediaID = reversed.id
        clip.sourceStart = .zero
        // The copy can be a frame shorter or longer than what was asked for.
        let speed = max(clip.speed, 0.01)
        clip.duration = max(MediaTime(ticks: 1), min(clip.duration, reversed.duration.scaled(by: 1 / speed)))
        timeline.clips[index] = clip
    }

    /// Makes a reversed clip play forwards again. If it was trimmed while
    /// reversed, it shows the matching part of the original.
    static func undoReverse(clipID: UUID, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        guard let origin = clip.reversedFrom else { return }
        // The end of the backwards copy is the start of the original stretch.
        let unusedAtEnd = max(.zero, origin.sourceDuration - clip.sourceStart - clip.sourceDuration)
        clip.mediaID = origin.mediaID
        clip.sourceStart = origin.sourceStart + (clip.isFreezeFrame
            ? max(.zero, origin.sourceDuration - clip.sourceStart)
            : unusedAtEnd)
        clip.reversedFrom = nil
        timeline.clips[index] = clip
    }

    /// Sets or removes the transition into a clip. The first clip has nothing
    /// before it, so it cannot have one.
    static func setTransition(clipID: UUID, transition: ClipTransition?, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        guard index > 0 || transition == nil else { throw TimelineEditError.noClipBefore }
        var cleaned = transition
        if let transition {
            let seconds = min(max(transition.duration.seconds, ClipTransition.durationRange.lowerBound), ClipTransition.durationRange.upperBound)
            cleaned = ClipTransition(kind: transition.kind, duration: MediaTime(seconds: seconds))
        }
        timeline.clips[index].transitionIn = cleaned
    }

    /// Sets a clip's Pan & Zoom: its Start position and, when the picture
    /// moves, the motion to the End position. Nil keeps the Start position
    /// throughout.
    static func setPanZoom(clipID: UUID, start: FrameBox, motion: ClipMotion?, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].framing.box = start.clamped()
        timeline.clips[index].motion = motion?.clamped()
    }

    /// Applies the editable look of `updated` (speed, framing, colour and
    /// transition) to the clip with the same id. Its place in the source and
    /// its sound are kept from the timeline.
    static func updateClip(_ updated: Clip, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: updated.id) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].framing = updated.framing.clamped()
        timeline.clips[index].look = updated.look.clamped()
        timeline.clips[index].motion = updated.motion?.clamped()
        timeline.clips[index].chromaKey = updated.chromaKey?.clamped()
        let current = timeline.clips[index]
        if current.isFreezeFrame {
            // A still has no speed; its length is set directly.
            timeline.clips[index].duration = updated.duration.clamped(minimumClipDuration, Clip.longestFreeze)
        } else if let ramp = updated.speedRamp {
            if ramp.clamped() != current.speedRamp {
                try setSpeedRamp(clipID: updated.id, ramp: ramp, in: &timeline)
            }
        } else {
            if current.speedRamp != nil {
                try setSpeedRamp(clipID: updated.id, ramp: nil, in: &timeline)
            }
            if updated.speed != timeline.clips[index].speed {
                try setSpeed(clipID: updated.id, speed: updated.speed, in: &timeline)
            }
        }
        try setTransition(clipID: updated.id, transition: index > 0 ? updated.transitionIn : nil, in: &timeline)
    }

    static func setVolume(clipID: UUID, volume: Double, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].volume = min(max(volume, 0), 2)
    }

    static func setMuted(clipID: UUID, muted: Bool, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].isMuted = muted
    }

    // MARK: Overlays and audio

    static let defaultOverlayDuration = MediaTime(seconds: 3)

    /// The lowest row on which a new item would not overlap another.
    static func freeLane<Item: TimedItem>(
        start: MediaTime, duration: MediaTime, among items: [Item], ignoring ignoredID: UUID? = nil,
        avoiding lockedLanes: Set<Int> = []
    ) -> Int {
        var lane = 0
        while lockedLanes.contains(lane) || items.contains(where: {
            $0.id != ignoredID && $0.lane == lane && $0.overlaps(start: start, duration: duration)
        }) {
            lane += 1
        }
        return lane
    }

    /// Adds a title or picture at `time`, three seconds long or up to the end
    /// of the video, whichever is shorter.
    @discardableResult
    static func addOverlay(
        _ content: OverlayContent, at time: MediaTime, size: Double, in timeline: inout Timeline
    ) throws -> UUID {
        let total = timeline.duration
        guard total > .zero else { throw TimelineEditError.emptyTimeline }
        let start = time.clamped(.zero, max(.zero, total - minimumClipDuration))
        let duration = min(defaultOverlayDuration, total - start)
        var overlay = Overlay(content: content, start: start, duration: duration, size: size)
        overlay.lane = lane(for: overlay, among: timeline.overlays, row: TimelineRow.overlay, in: timeline)
        timeline.overlays.append(overlay)
        return overlay.id
    }

    /// Adds a second video on top of the main one at `time`, as long as the
    /// file or up to the end of the main video.
    @discardableResult
    static func addVideoOverlay(media: MediaItem, at time: MediaTime, in timeline: inout Timeline) throws -> UUID {
        let total = timeline.duration
        guard total > .zero else { throw TimelineEditError.emptyTimeline }
        guard media.duration > .zero else { throw TimelineEditError.invalidClip }
        let start = time.clamped(.zero, max(.zero, total - minimumClipDuration))
        let duration = min(media.duration, total - start)
        var overlay = Overlay(
            content: .video(mediaID: media.id), start: start, duration: duration, size: Overlay.defaultVideoSize
        )
        overlay.lane = lane(for: overlay, among: timeline.overlays, row: TimelineRow.overlay, in: timeline)
        timeline.overlays.append(overlay)
        return overlay.id
    }

    /// Adds sound at `time`, as long as the file or up to the end of the video.
    @discardableResult
    static func addAudio(media: MediaItem, at time: MediaTime, in timeline: inout Timeline) throws -> UUID {
        let total = timeline.duration
        guard total > .zero else { throw TimelineEditError.emptyTimeline }
        guard media.duration > .zero else { throw TimelineEditError.invalidClip }
        let start = time.clamped(.zero, max(.zero, total - minimumClipDuration))
        let duration = min(media.duration, total - start)
        var clip = AudioClip(mediaID: media.id, start: start, sourceStart: .zero, duration: duration)
        clip.lane = lane(for: clip, among: timeline.audioClips, row: TimelineRow.audio, in: timeline)
        timeline.audioClips.append(clip)
        return clip.id
    }

    static func moveOverlay(id: UUID, toStart newStart: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        item.start = newStart.clamped(.zero, max(.zero, timeline.duration - item.duration))
        item.lane = lane(for: item, among: timeline.overlays, staying: true, row: TimelineRow.overlay, in: timeline)
        timeline.overlays[index] = item
    }

    static func moveAudio(id: UUID, toStart newStart: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.audioClips[index]
        item.start = newStart.clamped(.zero, max(.zero, timeline.duration - item.duration))
        item.lane = lane(for: item, among: timeline.audioClips, staying: true, row: TimelineRow.audio, in: timeline)
        timeline.audioClips[index] = item
    }

    /// Drags one edge of an overlay. Positive `delta` is later in time.
    /// `mediaDuration` is the length of the file behind a video overlay: its
    /// start cannot reveal anything from before the file begins, and its end
    /// cannot run past the end of the file.
    static func trimOverlay(
        id: UUID, edge: TrimEdge, by delta: MediaTime, mediaDuration: MediaTime? = nil, in timeline: inout Timeline
    ) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        let shortest = min(minimumClipDuration, item.duration)
        switch edge {
        case .leading:
            let end = item.end
            let earliest = item.isVideo ? max(.zero, item.start - item.sourceStart) : MediaTime.zero
            let newStart = (item.start + delta).clamped(earliest, max(item.start, end - shortest))
            if item.isVideo {
                item.sourceStart = max(.zero, item.sourceStart + (newStart - item.start))
            }
            // Keyframes are timed from the overlay's start, so they shift
            // to stay at the same moment of the video.
            let moved = newStart - item.start
            item.keyframes = item.keyframes.map { OverlayKeyframe(time: $0.time - moved, state: $0.state) }
            item.start = newStart
            item.duration = end - newStart
        case .trailing:
            var longest = max(shortest, timeline.duration - item.start)
            if item.isVideo, let mediaDuration {
                longest = max(shortest, min(longest, mediaDuration - item.sourceStart))
            }
            item.duration = (item.duration + delta).clamped(shortest, longest)
        }
        item.lane = lane(for: item, among: timeline.overlays, staying: true, row: TimelineRow.overlay, in: timeline)
        timeline.overlays[index] = item
    }

    /// Drags one edge of an audio clip. The leading edge cannot reveal sound
    /// from before the start of the file; the trailing edge cannot run past
    /// the end of the file or of the video.
    static func trimAudio(
        id: UUID, edge: TrimEdge, by delta: MediaTime, mediaDuration: MediaTime, in timeline: inout Timeline
    ) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.audioClips[index]
        let shortest = min(minimumClipDuration, item.duration)
        switch edge {
        case .leading:
            let end = item.end
            let earliest = max(.zero, item.start - item.sourceStart)
            let latest = max(item.start, end - shortest)
            let newStart = (item.start + delta).clamped(earliest, latest)
            item.sourceStart = item.sourceStart + (newStart - item.start)
            item.start = newStart
            item.duration = end - newStart
        case .trailing:
            let bySource = mediaDuration - item.sourceStart
            let byTimeline = timeline.duration - item.start
            let longest = max(shortest, min(bySource, byTimeline))
            item.duration = (item.duration + delta).clamped(shortest, longest)
        }
        clampFades(&item)
        item.lane = lane(for: item, among: timeline.audioClips, staying: true, row: TimelineRow.audio, in: timeline)
        timeline.audioClips[index] = item
    }

    static func removeOverlay(id: UUID, from timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.overlays.remove(at: index)
    }

    static func removeAudio(id: UUID, from timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips.remove(at: index)
    }

    /// Copies an overlay onto a free row at the same time, nudged down and
    /// right so the copy is visible.
    @discardableResult
    static func duplicateOverlay(id: UUID, in timeline: inout Timeline) throws -> UUID {
        guard var copy = timeline.overlays.first(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        copy.id = UUID()
        copy.centerX = min(copy.centerX + 0.05, 1)
        copy.centerY = min(copy.centerY + 0.05, 1)
        copy.lane = lane(for: copy, among: timeline.overlays, row: TimelineRow.overlay, in: timeline)
        timeline.overlays.append(copy)
        return copy.id
    }

    @discardableResult
    static func duplicateAudio(id: UUID, in timeline: inout Timeline) throws -> UUID {
        guard var copy = timeline.audioClips.first(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        copy.id = UUID()
        copy.lane = lane(for: copy, among: timeline.audioClips, row: TimelineRow.audio, in: timeline)
        timeline.audioClips.append(copy)
        return copy.id
    }

    /// Replaces an overlay's look and position. Time and row are kept from
    /// the timeline; out-of-range values are pulled back into range.
    static func updateOverlay(_ updated: Overlay, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == updated.id }) else { throw TimelineEditError.itemNotFound }
        var item = updated
        item.start = timeline.overlays[index].start
        item.duration = timeline.overlays[index].duration
        item.lane = timeline.overlays[index].lane
        item.sourceStart = timeline.overlays[index].sourceStart
        item.volume = min(max(item.volume, 0), 2)
        item.centerX = min(max(item.centerX, 0), 1)
        item.centerY = min(max(item.centerY, 0), 1)
        item.size = min(max(item.size, item.sizeRange.lowerBound), item.sizeRange.upperBound)
        item.opacity = min(max(item.opacity, 0), 1)
        item.rotationDegrees = min(max(item.rotationDegrees, -180), 180)
        item.keyframes = item.keyframes
            .map { OverlayKeyframe(time: $0.time, state: clamped($0.state, for: item)) }
            .sorted { $0.time < $1.time }
        item.chromaKey = item.isText ? nil : item.chromaKey?.clamped()
        timeline.overlays[index] = item
    }

    private static func clamped(_ state: OverlayState, for overlay: Overlay) -> OverlayState {
        OverlayState(
            centerX: min(max(state.centerX, 0), 1),
            centerY: min(max(state.centerY, 0), 1),
            size: min(max(state.size, overlay.sizeRange.lowerBound), overlay.sizeRange.upperBound),
            rotationDegrees: min(max(state.rotationDegrees, -180), 180),
            opacity: min(max(state.opacity, 0), 1)
        )
    }

    // MARK: Keyframes

    /// Fixes the overlay's state at `local` time (measured from its start).
    /// A keyframe already at that moment is replaced.
    static func setKeyframe(
        overlayID: UUID, at local: MediaTime, state: OverlayState, in timeline: inout Timeline
    ) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == overlayID }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        let time = local.clamped(.zero, item.duration)
        let keyframe = OverlayKeyframe(time: time, state: clamped(state, for: item))
        if let existing = item.keyframeIndex(near: time) {
            item.keyframes[existing] = keyframe
        } else {
            item.keyframes.append(keyframe)
            item.keyframes.sort { $0.time < $1.time }
        }
        timeline.overlays[index] = item
    }

    /// Removes the keyframe at `local` time. When the last one goes, the
    /// overlay stays as it looked at that moment.
    static func removeKeyframe(overlayID: UUID, at local: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == overlayID }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        guard let existing = item.keyframeIndex(near: local) else { throw TimelineEditError.itemNotFound }
        let state = item.keyframes[existing].state
        item.keyframes.remove(at: existing)
        if item.keyframes.isEmpty {
            item.baseState = state
        }
        timeline.overlays[index] = item
    }

    /// Removes all animation; the overlay stays as it looks at `local` time.
    static func clearKeyframes(overlayID: UUID, keepingStateAt local: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == overlayID }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        item.baseState = item.state(at: local)
        item.keyframes = []
        timeline.overlays[index] = item
    }

    // MARK: Sound tools

    static func setAudioRole(id: UUID, role: AudioRole, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips[index].role = role
        if role == .voice {
            timeline.audioClips[index].ducksUnderVoice = false
        }
    }

    static func setAudioDucking(id: UUID, ducks: Bool, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips[index].ducksUnderVoice = ducks && timeline.audioClips[index].role == .music
    }

    /// Moves a video clip's sound onto an audio row, where it can be moved,
    /// trimmed and faded on its own. The clip itself is muted.
    @discardableResult
    static func detachAudio(clipID: UUID, mediaHasAudio: Bool, in timeline: inout Timeline) throws -> UUID {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        let clip = timeline.clips[index]
        guard mediaHasAudio, !clip.isMuted, !clip.isFreezeFrame else { throw TimelineEditError.noSound }
        guard clip.speed == 1, clip.speedRamp == nil else { throw TimelineEditError.speedChanged }
        let start = timeline.startTime(ofClipAt: index)
        var audio = AudioClip(mediaID: clip.mediaID, start: start, sourceStart: clip.sourceStart, duration: clip.duration)
        audio.volume = clip.volume
        audio.lane = lane(for: audio, among: timeline.audioClips, row: TimelineRow.audio, in: timeline)
        timeline.audioClips.append(audio)
        timeline.clips[index].isMuted = true
        return audio.id
    }

    /// Cuts stretches out of a clip and closes the gaps. `ranges` are in
    /// seconds from the start of the clip as it plays on the timeline.
    /// Returns how many stretches were removed.
    @discardableResult
    static func cutOut(
        clipID: UUID, ranges: [(start: Double, end: Double)], in timeline: inout Timeline
    ) throws -> Int {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        let clip = timeline.clips[index]
        guard !clip.isFreezeFrame else { throw TimelineEditError.stillFrame }
        guard clip.speedRamp == nil else { throw TimelineEditError.speedRamped }
        let length = clip.duration.seconds
        let shortest = minimumClipDuration.seconds

        // What is kept: the gaps between the ranges.
        var kept: [(start: Double, end: Double)] = []
        var cursor = 0.0
        var removed = 0
        for range in ranges.sorted(by: { $0.start < $1.start }) {
            let start = min(max(range.start, cursor), length)
            let end = min(max(range.end, start), length)
            guard end > start else { continue }
            removed += 1
            if start - cursor >= shortest {
                kept.append((cursor, start))
            }
            cursor = end
        }
        if length - cursor >= shortest {
            kept.append((cursor, length))
        }
        guard !kept.isEmpty else { throw TimelineEditError.nothingLeft }
        let keptLength = kept.reduce(0) { $0 + ($1.end - $1.start) }
        guard length - keptLength > 0.001 else { return 0 }

        var pieces: [Clip] = []
        for (number, range) in kept.enumerated() {
            var piece = clip
            if number > 0 {
                piece.id = UUID()
                piece.transitionIn = nil
            }
            piece.sourceStart = clip.sourceStart + MediaTime(seconds: range.start).scaled(by: clip.speed)
            piece.duration = MediaTime(seconds: range.end - range.start)
            pieces.append(piece)
        }
        timeline.clips.replaceSubrange(index...index, with: pieces)
        return removed
    }

    /// Adds caption lines as titles near the bottom of the picture.
    /// Times are timeline seconds. Returns the ids of the titles added.
    @discardableResult
    static func addCaptions(
        _ lines: [CaptionLine], style: TextStyle, in timeline: inout Timeline
    ) throws -> [UUID] {
        let total = timeline.duration
        guard total > .zero else { throw TimelineEditError.emptyTimeline }
        var added: [UUID] = []
        for line in lines {
            let start = MediaTime(seconds: line.start).clamped(.zero, total)
            let end = MediaTime(seconds: max(line.end, line.start + 0.6)).clamped(.zero, total)
            guard end - start >= minimumClipDuration else { continue }
            var caption = style
            caption.text = line.text
            var overlay = Overlay(content: .text(caption), start: start, duration: end - start, size: 0.045)
            overlay.centerY = 0.84
            overlay.lane = lane(for: overlay, among: timeline.overlays, row: TimelineRow.overlay, in: timeline)
            timeline.overlays.append(overlay)
            added.append(overlay.id)
        }
        return added
    }

    static func setAudioVolume(id: UUID, volume: Double, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips[index].volume = min(max(volume, 0), 2)
    }

    static func setAudioMuted(id: UUID, muted: Bool, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips[index].isMuted = muted
    }

    static func setAudioFades(id: UUID, fadeIn: MediaTime, fadeOut: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        timeline.audioClips[index].fadeIn = max(fadeIn, .zero)
        timeline.audioClips[index].fadeOut = max(fadeOut, .zero)
        clampFades(&timeline.audioClips[index])
    }

    /// Each fade may use at most half of the clip, so they never overlap.
    private static func clampFades(_ clip: inout AudioClip) {
        let half = MediaTime(ticks: clip.duration.ticks / 2)
        clip.fadeIn = min(clip.fadeIn, half)
        clip.fadeOut = min(clip.fadeOut, half)
    }

    /// Call after the main track changed length: overlays and audio that now
    /// run past the end are shortened, and those that start after it are
    /// removed.
    static func fitAttachments(_ timeline: inout Timeline) {
        let total = timeline.duration
        timeline.overlays = timeline.overlays.compactMap { item in
            guard item.start < total else { return nil }
            var item = item
            item.duration = min(item.duration, total - item.start)
            return item.duration > .zero ? item : nil
        }
        timeline.audioClips = timeline.audioClips.compactMap { item in
            guard item.start < total else { return nil }
            var item = item
            item.duration = min(item.duration, total - item.start)
            clampFades(&item)
            return item.duration > .zero ? item : nil
        }
    }

    /// Repairs a timeline loaded from disk: drops clips, pictures and audio
    /// whose media is not in the project and pulls every range back inside its
    /// source. Returns how many items were dropped.
    @discardableResult
    static func sanitize(_ timeline: inout Timeline, media: [MediaItem]) -> Int {
        var dropped = 0
        var repaired: [Clip] = []
        for var clip in timeline.clips {
            guard let item = media.first(where: { $0.id == clip.mediaID }), item.duration > .zero else {
                dropped += 1
                continue
            }
            clip.speed = min(max(clip.speed, Clip.speedRange.lowerBound), Clip.speedRange.upperBound)
            clip.sourceStart = clip.sourceStart.clamped(.zero, item.duration)
            clip.speedRamp = clip.speedRamp?.clamped()
            if clip.isFreezeFrame {
                clip.speed = 1
                clip.speedRamp = nil
                clip.duration = min(clip.duration, Clip.longestFreeze)
            } else {
                clip.duration = min(clip.duration, (item.duration - clip.sourceStart).scaled(by: 1 / clip.speed))
            }
            if let origin = clip.reversedFrom, !media.contains(where: { $0.id == origin.mediaID }) {
                // The original is gone; the clip simply stays as it is.
                clip.reversedFrom = nil
            }
            clip.volume = min(max(clip.volume, 0), 2)
            clip.framing = clip.framing.clamped()
            clip.look = clip.look.clamped()
            clip.motion = clip.motion?.clamped()
            clip.chromaKey = clip.chromaKey?.clamped()
            guard clip.duration > .zero else {
                dropped += 1
                continue
            }
            repaired.append(clip)
        }
        timeline.clips = repaired

        let overlayCount = timeline.overlays.count
        timeline.overlays = timeline.overlays.compactMap { overlay in
            guard let mediaID = overlay.mediaID else { return overlay }
            guard let item = media.first(where: { $0.id == mediaID }) else { return nil }
            guard overlay.isVideo else { return overlay }
            guard item.duration > .zero else { return nil }
            var overlay = overlay
            overlay.sourceStart = overlay.sourceStart.clamped(.zero, item.duration)
            overlay.duration = min(overlay.duration, item.duration - overlay.sourceStart)
            overlay.volume = min(max(overlay.volume, 0), 2)
            return overlay.duration > .zero ? overlay : nil
        }
        let audioCount = timeline.audioClips.count
        timeline.audioClips = timeline.audioClips.compactMap { clip in
            guard let item = media.first(where: { $0.id == clip.mediaID }), item.duration > .zero else { return nil }
            var clip = clip
            clip.sourceStart = clip.sourceStart.clamped(.zero, item.duration)
            clip.duration = min(clip.duration, item.duration - clip.sourceStart)
            clip.volume = min(max(clip.volume, 0), 2)
            return clip.duration > .zero ? clip : nil
        }
        let beforeFit = timeline.overlays.count + timeline.audioClips.count
        fitAttachments(&timeline)
        let afterFit = timeline.overlays.count + timeline.audioClips.count
        dropped += (overlayCount + audioCount) - beforeFit + (beforeFit - afterFit)
        return dropped
    }
}
