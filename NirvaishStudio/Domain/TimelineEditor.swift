import Foundation

enum TimelineEditError: LocalizedError, Equatable {
    case clipNotFound
    case noClipAtPlayhead
    case tooCloseToEdge
    case invalidClip
    case invalidIndex

    var errorDescription: String? {
        switch self {
        case .clipNotFound: return "That clip is no longer on the timeline."
        case .noClipAtPlayhead: return "Move the playhead over a clip first."
        case .tooCloseToEdge: return "The playhead is too close to the edge of the clip to split there."
        case .invalidClip: return "That clip has no playable length."
        case .invalidIndex: return "The clip cannot be moved there."
        }
    }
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
        var first = clip
        first.duration = offset
        var second = clip
        second.id = UUID()
        second.sourceStart = clip.sourceStart + offset
        second.duration = clip.duration - offset
        timeline.clips[index] = first
        timeline.clips.insert(second, at: index + 1)
        return (first.id, second.id)
    }

    /// Moves the clip's start within its source. A positive `delta` trims the
    /// beginning off; a negative one restores it. The result is clamped so the
    /// clip never starts before the source does and never gets shorter than
    /// `minimumClipDuration`.
    static func trimLeading(clipID: UUID, by delta: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        let latestStart = max(clip.sourceStart, clip.sourceEnd - minimumClipDuration)
        let newStart = (clip.sourceStart + delta).clamped(.zero, latestStart)
        let applied = newStart - clip.sourceStart
        clip.sourceStart = newStart
        clip.duration = clip.duration - applied
        timeline.clips[index] = clip
    }

    /// Moves the clip's end within its source. A positive `delta` extends the
    /// clip; a negative one trims the end off. Clamped to the source length and
    /// to `minimumClipDuration`.
    static func trimTrailing(clipID: UUID, by delta: MediaTime, mediaDuration: MediaTime, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        var clip = timeline.clips[index]
        let shortest = min(minimumClipDuration, clip.duration)
        let longest = max(shortest, mediaDuration - clip.sourceStart)
        clip.duration = (clip.duration + delta).clamped(shortest, longest)
        timeline.clips[index] = clip
    }

    static func setVolume(clipID: UUID, volume: Double, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].volume = min(max(volume, 0), 2)
    }

    static func setMuted(clipID: UUID, muted: Bool, in timeline: inout Timeline) throws {
        guard let index = timeline.index(ofClip: clipID) else { throw TimelineEditError.clipNotFound }
        timeline.clips[index].isMuted = muted
    }

    /// Repairs a timeline loaded from disk: drops clips whose media is not in
    /// the project and pulls every range back inside its source. Returns how
    /// many clips were dropped.
    @discardableResult
    static func sanitize(_ timeline: inout Timeline, media: [MediaItem]) -> Int {
        var dropped = 0
        var repaired: [Clip] = []
        for var clip in timeline.clips {
            guard let item = media.first(where: { $0.id == clip.mediaID }), item.duration > .zero else {
                dropped += 1
                continue
            }
            clip.sourceStart = clip.sourceStart.clamped(.zero, item.duration)
            clip.duration = min(clip.duration, item.duration - clip.sourceStart)
            clip.volume = min(max(clip.volume, 0), 2)
            guard clip.duration > .zero else {
                dropped += 1
                continue
            }
            repaired.append(clip)
        }
        timeline.clips = repaired
        return dropped
    }
}
