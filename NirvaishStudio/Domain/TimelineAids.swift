import Foundation

/// The numbers along the top of the timeline. Pure arithmetic, so the same
/// rules can be tested without a screen.
enum TimelineRuler {
    struct Mark: Equatable {
        let seconds: Double
        /// Only the longer ticks carry a time.
        let label: String?
    }

    /// The gaps a label can stand for, in seconds.
    static let steps: [Double] = [0.5, 1, 2, 5, 10, 15, 30, 60, 120, 300, 600]

    /// The smallest gap whose labels are at least `minimumSpacing` points
    /// apart at this zoom.
    static func labelStep(pixelsPerSecond: Double, minimumSpacing: Double = 64) -> Double {
        guard pixelsPerSecond > 0 else { return steps[steps.count - 1] }
        return steps.first { $0 * pixelsPerSecond >= minimumSpacing } ?? steps[steps.count - 1]
    }

    /// How many short ticks one labelled gap is cut into.
    static func divisions(for step: Double) -> Int {
        switch step {
        case 0.5, 5, 300: return 5
        case 15, 30: return 3
        default: return 2
        }
    }

    /// Every tick from `start` to `end` seconds (both clamped to the
    /// project), in order.
    static func marks(from start: Double, to end: Double, duration: Double, pixelsPerSecond: Double) -> [Mark] {
        let step = labelStep(pixelsPerSecond: pixelsPerSecond)
        let parts = divisions(for: step)
        let minor = step / Double(parts)
        let lower = max(start, 0)
        let upper = min(end, max(duration, 0))
        guard minor > 0, upper >= lower else { return [] }
        // Counted in whole ticks, so rounding never drops or doubles one.
        let first = Int((lower / minor - 0.0001).rounded(.up))
        let last = Int((upper / minor + 0.0001).rounded(.down))
        guard last >= first, last - first < 2_000 else { return [] }
        return (first...last).map { index in
            let seconds = Double(index) * minor
            return Mark(seconds: seconds, label: index % parts == 0 ? label(seconds) : nil)
        }
    }

    /// `0:05`, or `0:05.5` between whole seconds.
    static func label(_ seconds: Double) -> String {
        let tenths = Int((max(seconds, 0) * 10).rounded())
        let whole = tenths / 10
        if tenths % 10 == 0 {
            return String(format: "%d:%02d", whole / 60, whole % 60)
        }
        return String(format: "%d:%02d.%d", whole / 60, whole % 60, tenths % 10)
    }
}

/// Makes an edge that is being dragged catch on nearby edges and on the
/// playhead, so things line up without zooming in.
enum TimelineSnap {
    /// The moments worth lining up with: the start and end of the video, the
    /// playhead, and both ends of every title, picture, video on top and
    /// sound, leaving out the item being dragged. `includeClipEdges` adds the
    /// joins between main clips; it is left out while a main clip is being
    /// trimmed, because those joins move with it.
    static func points(
        in timeline: Timeline, playhead: MediaTime, excluding id: UUID?, includeClipEdges: Bool
    ) -> [MediaTime] {
        var result: Set<MediaTime> = [playhead]
        if includeClipEdges {
            result.insert(.zero)
            result.insert(timeline.duration)
            let clips = timeline.clips
            for index in clips.indices {
                let start = timeline.startTime(ofClipAt: index)
                result.insert(start)
                result.insert(start + clips[index].duration)
            }
        }
        for overlay in timeline.overlays where overlay.id != id {
            result.insert(overlay.start)
            result.insert(overlay.end)
        }
        for audio in timeline.audioClips where audio.id != id {
            result.insert(audio.start)
            result.insert(audio.end)
        }
        return result.sorted()
    }

    /// `delta` nudged so that one of `edges`, once moved by it, lands on the
    /// nearest of `points` within `tolerance`. Returns the point caught, or
    /// nil when nothing was near enough and `delta` is unchanged.
    static func adjust(
        _ delta: MediaTime, edges: [MediaTime], points: [MediaTime], tolerance: MediaTime
    ) -> (delta: MediaTime, point: MediaTime?) {
        var best: (distance: Int64, shift: Int64, point: MediaTime)?
        for edge in edges {
            let moved = edge.ticks + delta.ticks
            for point in points {
                let shift = point.ticks - moved
                let distance = shift < 0 ? -shift : shift
                guard distance <= tolerance.ticks else { continue }
                if best == nil || distance < best!.distance {
                    best = (distance, shift, point)
                }
            }
        }
        guard let best else { return (delta, nil) }
        return (MediaTime(ticks: delta.ticks + best.shift), best.point)
    }
}

/// The loudness of a file, cut down to the bars drawn on a clip.
enum Waveform {
    /// One loudness value for each stretch of sound this long.
    static let windowSeconds = 0.05

    /// `count` bars for the part of the file from `sourceStart` lasting
    /// `sourceDuration` seconds. Each bar is the loudest window it covers,
    /// 0 to 1. Past the end of the file the bars are silent.
    static func bars(
        from peaks: [Float], sourceStart: Double, sourceDuration: Double, count: Int,
        windowSeconds: Double = Waveform.windowSeconds
    ) -> [Float] {
        guard count > 0 else { return [] }
        guard !peaks.isEmpty, sourceDuration > 0, windowSeconds > 0 else {
            return [Float](repeating: 0, count: count)
        }
        let perBar = sourceDuration / Double(count)
        return (0..<count).map { index in
            let from = (sourceStart + Double(index) * perBar) / windowSeconds
            let to = (sourceStart + Double(index + 1) * perBar) / windowSeconds
            // The nudge keeps a boundary that should be a whole number from
            // spilling into the next window through rounding.
            let first = max(Int((from + 1e-6).rounded(.down)), 0)
            let last = min(max(Int((to - 1e-6).rounded(.up)), first + 1), peaks.count)
            guard first < last else { return 0 }
            var loudest: Float = 0
            for window in first..<last where peaks[window] > loudest {
                loudest = peaks[window]
            }
            return min(max(loudest, 0), 1)
        }
    }

    /// Scales so the loudest moment of the file fills the height. A file
    /// that is nearly silent throughout is not blown up into noise.
    static func normalized(_ peaks: [Float]) -> [Float] {
        let loudest = peaks.max() ?? 0
        guard loudest > 0 else { return peaks }
        let scale = 1 / max(loudest, 0.05)
        return peaks.map { min($0 * scale, 1) }
    }
}

extension TimelineEditor {
    /// Puts the same transition on every join between two main clips, or
    /// takes them all away. Returns how many joins there are.
    @discardableResult
    static func setTransitionOnEveryJoin(_ transition: ClipTransition?, in timeline: inout Timeline) throws -> Int {
        let ids = timeline.clips.dropFirst().map(\.id)
        for id in ids {
            try setTransition(clipID: id, transition: transition, in: &timeline)
        }
        return ids.count
    }
}
