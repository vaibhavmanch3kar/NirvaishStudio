import Foundation

/// Rational time used everywhere in the editing model.
///
/// Time is stored as an integer number of ticks on a fixed timescale of
/// 60 000 per second, which divides evenly by 24, 25, 30, 50 and 60 fps.
/// It converts losslessly to `CMTime(value: ticks, timescale: 60_000)`.
struct MediaTime: Codable, Hashable, Comparable, Sendable {
    static let timescale: Int32 = 60_000
    static let zero = MediaTime(ticks: 0)

    var ticks: Int64

    init(ticks: Int64) {
        self.ticks = ticks
    }

    init(seconds: Double) {
        let safe = seconds.isFinite ? seconds : 0
        let value = (safe * Double(Self.timescale)).rounded()
        self.ticks = Int64(exactly: value) ?? (value > 0 ? .max : .min)
    }

    var seconds: Double {
        Double(ticks) / Double(Self.timescale)
    }

    static func < (lhs: MediaTime, rhs: MediaTime) -> Bool {
        lhs.ticks < rhs.ticks
    }

    // Sums stop at the largest value instead of trapping, so absurd numbers
    // in a damaged project file cannot crash the app.
    private static func sum(_ a: Int64, _ b: Int64) -> Int64 {
        let (value, overflow) = a.addingReportingOverflow(b)
        guard overflow else { return value }
        return b > 0 ? .max : .min
    }

    private static func difference(_ a: Int64, _ b: Int64) -> Int64 {
        let (value, overflow) = a.subtractingReportingOverflow(b)
        guard overflow else { return value }
        return b < 0 ? .max : .min
    }

    static func + (lhs: MediaTime, rhs: MediaTime) -> MediaTime {
        MediaTime(ticks: sum(lhs.ticks, rhs.ticks))
    }

    static func - (lhs: MediaTime, rhs: MediaTime) -> MediaTime {
        MediaTime(ticks: difference(lhs.ticks, rhs.ticks))
    }

    static func += (lhs: inout MediaTime, rhs: MediaTime) {
        lhs.ticks = sum(lhs.ticks, rhs.ticks)
    }

    static func -= (lhs: inout MediaTime, rhs: MediaTime) {
        lhs.ticks = difference(lhs.ticks, rhs.ticks)
    }

    /// This time multiplied by `factor`, rounded to the nearest tick.
    func scaled(by factor: Double) -> MediaTime {
        let value = (Double(ticks) * factor).rounded()
        guard value.isFinite else { return .zero }
        return MediaTime(ticks: Int64(exactly: value) ?? (value > 0 ? .max : .min))
    }

    /// Clamps into `lower...upper`. If the bounds are inverted, `lower` wins.
    func clamped(_ lower: MediaTime, _ upper: MediaTime) -> MediaTime {
        if upper < lower { return lower }
        return min(max(self, lower), upper)
    }

    /// Rounds to the nearest frame boundary of the given frame rate.
    func snapped(toFrameRate fps: Int) -> MediaTime {
        guard fps > 0 else { return self }
        let perFrame = Int64(Self.timescale) / Int64(fps)
        guard perFrame > 0 else { return self }
        let positive = max(ticks, 0)
        return MediaTime(ticks: ((positive + perFrame / 2) / perFrame) * perFrame)
    }

    /// `m:ss.cc` for the transport display.
    var timecode: String {
        let totalCentiseconds = Int((max(seconds, 0) * 100).rounded())
        let minutes = totalCentiseconds / 6000
        let secs = (totalCentiseconds / 100) % 60
        let centis = totalCentiseconds % 100
        return String(format: "%d:%02d.%02d", minutes, secs, centis)
    }

    /// `m:ss` for compact labels.
    var shortLabel: String {
        let total = Int(max(seconds, 0).rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
