import Foundation

/// A change of speed across one clip (speed ramping): the speed at five
/// evenly spaced places along the part of the source the clip shows, with a
/// straight line between neighbours.
///
/// The speeds are a shape. A clip's `speed` holds the average that the shape
/// gives, so its length on the timeline follows from that as for any clip.
struct SpeedRamp: Codable, Equatable, Sendable {
    /// How many points the clip editor shows sliders for.
    static let pointCount = 5
    /// The two halves of a split clip keep the shape with this many points,
    /// so nothing already on the timeline moves.
    static let splitPointCount = 33
    static let mostPoints = 65
    /// The ramp is played as this many short pieces, each at one speed.
    static let segmentCount = 40

    /// Speeds at evenly spaced places from the start to the end. A ramp made
    /// in the clip editor has five: the start, a quarter, the middle, three
    /// quarters and the end.
    var points: [Double]

    init(points: [Double]) {
        self.points = points
    }

    /// Every speed one the app can play, and a sensible number of points.
    func clamped() -> SpeedRamp {
        var cleaned = points.map { min(max($0.isFinite ? $0 : 1, Clip.speedRange.lowerBound), Clip.speedRange.upperBound) }
        if cleaned.isEmpty { cleaned = [1] }
        guard cleaned.count < 2 || cleaned.count > Self.mostPoints else { return SpeedRamp(points: cleaned) }
        let source = SpeedRamp(points: cleaned)
        return SpeedRamp(points: (0..<Self.pointCount).map {
            source.speed(at: Double($0) / Double(Self.pointCount - 1))
        })
    }

    /// Whether the clip editor's five sliders can show this ramp exactly.
    var hasEditablePoints: Bool { points.count == Self.pointCount }

    /// The speed at `position`, 0 being the start of the clip's source and 1
    /// its end.
    func speed(at position: Double) -> Double {
        guard let first = points.first, let last = points.last else { return 1 }
        guard points.count > 1 else { return first }
        let place = min(max(position, 0), 1) * Double(points.count - 1)
        let lower = min(Int(place.rounded(.down)), points.count - 2)
        let amount = place - Double(lower)
        if lower < 0 { return first }
        if lower >= points.count - 1 { return last }
        return points[lower] + (points[lower + 1] - points[lower]) * amount
    }

    /// The source is cut into `segmentCount` equal pieces. This is the share
    /// of the clip's time on the timeline each piece takes: slow pieces take
    /// more. The shares add up to 1.
    var timeShares: [Double] {
        let count = Self.segmentCount
        let slowness = (0..<count).map { index -> Double in
            1 / max(speed(at: (Double(index) + 0.5) / Double(count)), 0.01)
        }
        let total = slowness.reduce(0, +)
        guard total > 0 else { return Array(repeating: 1 / Double(count), count: count) }
        return slowness.map { $0 / total }
    }

    /// The one speed that would make the clip just as long.
    var averageSpeed: Double {
        let count = Self.segmentCount
        let slowness = (0..<count).reduce(0.0) { sum, index in
            sum + 1 / max(speed(at: (Double(index) + 0.5) / Double(count)), 0.01)
        }
        return slowness > 0 ? Double(count) / slowness : 1
    }

    /// How far through its source the clip has got when `timeFraction` of its
    /// time on the timeline has passed. Both run from 0 to 1.
    func sourceFraction(atTimeFraction timeFraction: Double) -> Double {
        let target = min(max(timeFraction, 0), 1)
        let shares = timeShares
        var elapsed = 0.0
        for (index, share) in shares.enumerated() {
            if target <= elapsed + share || index == shares.count - 1 {
                let inside = share > 0 ? min(max((target - elapsed) / share, 0), 1) : 0
                return (Double(index) + inside) / Double(shares.count)
            }
            elapsed += share
        }
        return 1
    }

    /// How much of the clip's time on the timeline has passed when it has
    /// got `sourceFraction` of the way through its source. The opposite of
    /// `sourceFraction(atTimeFraction:)`.
    func timeFraction(atSourceFraction sourceFraction: Double) -> Double {
        let target = min(max(sourceFraction, 0), 1)
        let shares = timeShares
        let place = target * Double(shares.count)
        let whole = min(Int(place.rounded(.down)), shares.count - 1)
        let before = shares.prefix(whole).reduce(0, +)
        return min(before + shares[whole] * (place - Double(whole)), 1)
    }

    /// The same shape over only the stretch from `start` to `end` of the
    /// source (both 0 to 1), for the two halves of a split clip. Finely
    /// sampled, so the halves play as the whole clip did.
    func resampled(from start: Double, to end: Double) -> SpeedRamp {
        SpeedRamp(points: (0..<Self.splitPointCount).map { index in
            speed(at: start + (end - start) * Double(index) / Double(Self.splitPointCount - 1))
        })
    }

    /// Ready-made shapes offered in the clip editor.
    enum Preset: String, CaseIterable, Identifiable, Sendable {
        case speedUp
        case slowDown
        case slowMiddle
        case fastMiddle

        var id: String { rawValue }

        var title: String {
            switch self {
            case .speedUp: return "Speed up"
            case .slowDown: return "Slow down"
            case .slowMiddle: return "Slow in the middle"
            case .fastMiddle: return "Fast in the middle"
            }
        }

        var ramp: SpeedRamp {
            switch self {
            case .speedUp: return SpeedRamp(points: [0.5, 0.875, 1.25, 1.625, 2])
            case .slowDown: return SpeedRamp(points: [2, 1.625, 1.25, 0.875, 0.5])
            case .slowMiddle: return SpeedRamp(points: [1.5, 1, 0.4, 1, 1.5])
            case .fastMiddle: return SpeedRamp(points: [0.75, 1.5, 3, 1.5, 0.75])
            }
        }
    }

    static let pointNames = ["Start", "Early", "Middle", "Late", "End"]
}

/// What a clip showed before it was turned to play backwards, so it can be
/// turned back. A reversed clip plays a new file, written from this stretch
/// of the original with its frames in the opposite order.
struct ReverseOrigin: Codable, Equatable, Sendable {
    var mediaID: UUID
    var sourceStart: MediaTime
    var sourceDuration: MediaTime
}

extension Clip {
    /// A still may be this long at most.
    static let longestFreeze = MediaTime(seconds: 30)
    /// Playing backwards writes a new copy and keeps its sound in memory
    /// while it does, so it is offered for parts of a video up to this long.
    static let longestReverse = MediaTime(seconds: 600)
    static let defaultFreeze = MediaTime(seconds: 2)
    /// How long a photo added to the main row plays to begin with.
    static let defaultPhoto = MediaTime(seconds: 4)

    var isReversed: Bool { reversedFrom != nil }

    /// How far into the part of the source it shows the clip has got after
    /// `offset` of its time on the timeline.
    func sourceOffset(atTimelineOffset offset: MediaTime) -> MediaTime {
        guard !isFreezeFrame, duration > .zero else { return .zero }
        let inside = offset.clamped(.zero, duration)
        if let speedRamp {
            let fraction = speedRamp.sourceFraction(atTimeFraction: Double(inside.ticks) / Double(duration.ticks))
            return sourceDuration.scaled(by: fraction)
        }
        return inside.scaled(by: speed)
    }

    /// How far into its time on the timeline the clip is when it shows the
    /// moment `offset` into the part of the source it uses.
    func timelineOffset(atSourceOffset offset: MediaTime) -> MediaTime {
        let source = sourceDuration
        guard !isFreezeFrame, source > .zero else { return .zero }
        let inside = offset.clamped(.zero, source)
        if let speedRamp {
            let fraction = speedRamp.timeFraction(atSourceFraction: Double(inside.ticks) / Double(source.ticks))
            return duration.scaled(by: fraction)
        }
        return inside.scaled(by: 1 / max(speed, 0.01))
    }
}
