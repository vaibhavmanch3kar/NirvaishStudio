import Foundation

enum TimelineEditError: LocalizedError, Equatable {
    case clipNotFound
    case noClipAtPlayhead
    case tooCloseToEdge
    case invalidClip
    case invalidIndex
    case emptyTimeline
    case itemNotFound
    case insideTransition
    case noClipBefore

    var errorDescription: String? {
        switch self {
        case .clipNotFound: return "That clip is no longer on the timeline."
        case .noClipAtPlayhead: return "Move the playhead over a clip first."
        case .tooCloseToEdge: return "The playhead is too close to the edge of the clip to split there."
        case .invalidClip: return "That clip has no playable length."
        case .invalidIndex: return "The clip cannot be moved there."
        case .emptyTimeline: return "Add a video first. Text, photos and audio sit on top of the video."
        case .itemNotFound: return "That item is no longer on the timeline."
        case .insideTransition: return "The playhead is inside a transition. Move it clear of the transition to split."
        case .noClipBefore: return "The first clip has nothing before it to make a transition from."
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
        second.sourceStart = clip.sourceStart + offset.scaled(by: clip.speed)
        second.duration = clip.duration - offset
        second.transitionIn = nil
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
        let longest = max(shortest, (mediaDuration - clip.sourceStart).scaled(by: 1 / speed))
        clip.duration = (clip.duration + delta).clamped(shortest, longest)
        timeline.clips[index] = clip
    }

    /// Changes how fast a clip plays. It keeps showing the same part of the
    /// source, so its length on the timeline changes instead.
    static func setSpeed(clipID: UUID, speed: Double, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        let source = clip.sourceDuration
        var newSpeed = min(max(speed, Clip.speedRange.lowerBound), Clip.speedRange.upperBound)
        // Never so fast that the clip drops below the shortest allowed length.
        let fastest = source.seconds / minimumClipDuration.seconds
        if fastest > 0 { newSpeed = min(newSpeed, max(fastest, Clip.speedRange.lowerBound)) }
        clip.duration = max(MediaTime(ticks: 1), source.scaled(by: 1 / newSpeed))
        clip.speed = newSpeed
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

    /// Applies the editable look of `updated` (speed, framing, colour and
    /// transition) to the clip with the same id. Its place in the source and
    /// its sound are kept from the timeline.
    static func updateClip(_ updated: Clip, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: updated.id) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].framing = updated.framing.clamped()
        timeline.clips[index].look = updated.look.clamped()
        if updated.speed != timeline.clips[index].speed {
            try setSpeed(clipID: updated.id, speed: updated.speed, in: &timeline)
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
        start: MediaTime, duration: MediaTime, among items: [Item], ignoring ignoredID: UUID? = nil
    ) -> Int {
        var lane = 0
        while items.contains(where: {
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
        overlay.lane = freeLane(start: start, duration: duration, among: timeline.overlays)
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
        clip.lane = freeLane(start: start, duration: duration, among: timeline.audioClips)
        timeline.audioClips.append(clip)
        return clip.id
    }

    static func moveOverlay(id: UUID, toStart newStart: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        item.start = newStart.clamped(.zero, max(.zero, timeline.duration - item.duration))
        item.lane = freeLane(start: item.start, duration: item.duration, among: timeline.overlays, ignoring: id)
        timeline.overlays[index] = item
    }

    static func moveAudio(id: UUID, toStart newStart: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.audioClips.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.audioClips[index]
        item.start = newStart.clamped(.zero, max(.zero, timeline.duration - item.duration))
        item.lane = freeLane(start: item.start, duration: item.duration, among: timeline.audioClips, ignoring: id)
        timeline.audioClips[index] = item
    }

    /// Drags one edge of an overlay. Positive `delta` is later in time.
    static func trimOverlay(id: UUID, edge: TrimEdge, by delta: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.overlays.firstIndex(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        var item = timeline.overlays[index]
        let shortest = min(minimumClipDuration, item.duration)
        switch edge {
        case .leading:
            let end = item.end
            let newStart = (item.start + delta).clamped(.zero, max(item.start, end - shortest))
            item.start = newStart
            item.duration = end - newStart
        case .trailing:
            let longest = max(shortest, timeline.duration - item.start)
            item.duration = (item.duration + delta).clamped(shortest, longest)
        }
        item.lane = freeLane(start: item.start, duration: item.duration, among: timeline.overlays, ignoring: id)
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
        item.lane = freeLane(start: item.start, duration: item.duration, among: timeline.audioClips, ignoring: id)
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
        copy.lane = freeLane(start: copy.start, duration: copy.duration, among: timeline.overlays)
        timeline.overlays.append(copy)
        return copy.id
    }

    @discardableResult
    static func duplicateAudio(id: UUID, in timeline: inout Timeline) throws -> UUID {
        guard var copy = timeline.audioClips.first(where: { $0.id == id }) else { throw TimelineEditError.itemNotFound }
        copy.id = UUID()
        copy.lane = freeLane(start: copy.start, duration: copy.duration, among: timeline.audioClips)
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
        item.centerX = min(max(item.centerX, 0), 1)
        item.centerY = min(max(item.centerY, 0), 1)
        item.size = min(max(item.size, item.sizeRange.lowerBound), item.sizeRange.upperBound)
        item.opacity = min(max(item.opacity, 0), 1)
        item.rotationDegrees = min(max(item.rotationDegrees, -180), 180)
        timeline.overlays[index] = item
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
            clip.duration = min(clip.duration, (item.duration - clip.sourceStart).scaled(by: 1 / clip.speed))
            clip.volume = min(max(clip.volume, 0), 2)
            clip.framing = clip.framing.clamped()
            clip.look = clip.look.clamped()
            guard clip.duration > .zero else {
                dropped += 1
                continue
            }
            repaired.append(clip)
        }
        timeline.clips = repaired

        let overlayCount = timeline.overlays.count
        timeline.overlays.removeAll { overlay in
            guard let mediaID = overlay.imageMediaID else { return false }
            return !media.contains { $0.id == mediaID }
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
