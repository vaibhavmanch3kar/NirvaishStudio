import Foundation

/// Where an overlay is and how it looks at one moment.
struct OverlayState: Codable, Equatable, Sendable {
    var centerX: Double
    var centerY: Double
    var size: Double
    var rotationDegrees: Double
    var opacity: Double

    static func blend(_ a: OverlayState, _ b: OverlayState, _ amount: Double) -> OverlayState {
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * amount }
        return OverlayState(
            centerX: mix(a.centerX, b.centerX),
            centerY: mix(a.centerY, b.centerY),
            size: mix(a.size, b.size),
            rotationDegrees: mix(a.rotationDegrees, b.rotationDegrees),
            opacity: mix(a.opacity, b.opacity)
        )
    }
}

/// A fixed point of an overlay's animation. Between two keyframes the
/// overlay glides from one state to the next.
struct OverlayKeyframe: Codable, Equatable, Sendable {
    /// Measured from the start of the overlay.
    var time: MediaTime
    var state: OverlayState
}

extension Overlay {
    /// Two keyframes closer than this are treated as the same one.
    static let keyframeTolerance = MediaTime(ticks: 1_000)

    var isAnimated: Bool { !keyframes.isEmpty }

    /// The overlay's own values, used when it has no keyframes.
    var baseState: OverlayState {
        get {
            OverlayState(centerX: centerX, centerY: centerY, size: size, rotationDegrees: rotationDegrees, opacity: opacity)
        }
        set {
            centerX = newValue.centerX
            centerY = newValue.centerY
            size = newValue.size
            rotationDegrees = newValue.rotationDegrees
            opacity = newValue.opacity
        }
    }

    /// The state at `local` time (measured from the overlay's start). Motion
    /// eases in and out of each keyframe, and holds before the first and
    /// after the last.
    func state(at local: MediaTime) -> OverlayState {
        guard let first = keyframes.first, let last = keyframes.last else { return baseState }
        if local <= first.time { return first.state }
        if local >= last.time { return last.state }
        for index in 1..<keyframes.count where local <= keyframes[index].time {
            let from = keyframes[index - 1]
            let to = keyframes[index]
            let span = Double(to.time.ticks - from.time.ticks)
            guard span > 0 else { return to.state }
            let linear = Double(local.ticks - from.time.ticks) / span
            let eased = linear * linear * (3 - 2 * linear)
            return OverlayState.blend(from.state, to.state, eased)
        }
        return last.state
    }

    /// A copy whose own values are those of the given moment.
    func resolved(at local: MediaTime) -> Overlay {
        var copy = self
        copy.baseState = state(at: local)
        return copy
    }

    func keyframeIndex(near local: MediaTime) -> Int? {
        keyframes.firstIndex { abs($0.time.ticks - local.ticks) <= Self.keyframeTolerance.ticks }
    }

    /// The largest size the overlay reaches, so it can be drawn once at full
    /// sharpness and scaled down.
    var largestSize: Double {
        max(size, keyframes.map(\.state.size).max() ?? 0)
    }
}

/// A slow push or drift across a clip (often called a Ken Burns move): the
/// picture glides from the clip's framing to these values by its end.
struct ClipMotion: Codable, Equatable, Sendable {
    var endZoom: Double = 1.3
    var endOffsetX: Double = 0
    var endOffsetY: Double = 0

    func clamped() -> ClipMotion {
        ClipMotion(
            endZoom: min(max(endZoom, ClipFraming.zoomRange.lowerBound), ClipFraming.zoomRange.upperBound),
            endOffsetX: min(max(endOffsetX, -1), 1),
            endOffsetY: min(max(endOffsetY, -1), 1)
        )
    }
}

/// Makes one colour of a picture see-through (green screen).
struct ChromaKey: Codable, Equatable, Sendable {
    /// Hue of the colour to remove, 0 to 1 around the colour wheel.
    var hue: Double = ChromaKey.greenHue
    /// How far from that hue still counts, 0.03 (strict) to 0.25 (loose).
    var tolerance: Double = 0.1

    static let greenHue = 1.0 / 3.0
    static let blueHue = 2.0 / 3.0
    static let toleranceRange: ClosedRange<Double> = 0.03...0.25

    func clamped() -> ChromaKey {
        ChromaKey(
            hue: min(max(hue, 0), 1),
            tolerance: min(max(tolerance, Self.toleranceRange.lowerBound), Self.toleranceRange.upperBound)
        )
    }

    /// Whether a colour (components 0 to 1) is removed. Dull and dark
    /// colours are kept whatever their hue, so shadows and greys survive.
    func removes(red: Double, green: Double, blue: Double) -> Bool {
        let high = max(red, green, blue)
        let low = min(red, green, blue)
        let spread = high - low
        guard high > 0.2, spread / high > 0.3 else { return false }
        var pixelHue: Double
        if high == red {
            pixelHue = ((green - blue) / spread).truncatingRemainder(dividingBy: 6)
        } else if high == green {
            pixelHue = (blue - red) / spread + 2
        } else {
            pixelHue = (red - green) / spread + 4
        }
        pixelHue /= 6
        if pixelHue < 0 { pixelHue += 1 }
        let distance = abs(pixelHue - hue)
        return min(distance, 1 - distance) <= tolerance
    }
}

enum AudioRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case music
    case voice

    var id: String { rawValue }
    var title: String { self == .music ? "Music" : "Voice" }
}

/// Works out how loud an added audio clip is at each moment: its volume,
/// its fades, and (for music, when ducking is on) the dip under voice clips.
enum AudioEnvelope {
    /// Music drops to this share of its level under a voice.
    static let duckLevel = 0.25
    /// How long the dip takes to go down and to come back.
    static let duckRamp = MediaTime(seconds: 0.3)

    struct Point: Equatable {
        var time: MediaTime
        var gain: Double
    }

    /// When voice clips that can be heard are playing.
    static func voiceRanges(in timeline: Timeline) -> [(start: MediaTime, end: MediaTime)] {
        timeline.audioClips
            .filter { $0.role == .voice && !$0.isMuted && $0.volume > 0 }
            .map { ($0.start, $0.end) }
    }

    /// Loudness of `clip` at a timeline time inside it.
    static func gain(
        of clip: AudioClip, at time: MediaTime, voiceRanges: [(start: MediaTime, end: MediaTime)]
    ) -> Double {
        let local = (time - clip.start).seconds
        let length = clip.duration.seconds
        var gain = clip.volume
        let fadeIn = clip.fadeIn.seconds
        let fadeOut = clip.fadeOut.seconds
        if fadeIn > 0, local < fadeIn {
            gain *= max(local / fadeIn, 0)
        }
        if fadeOut > 0, local > length - fadeOut {
            gain *= max((length - local) / fadeOut, 0)
        }
        if clip.ducksUnderVoice, clip.role == .music {
            let ramp = duckRamp.seconds
            var duck = 1.0
            for range in voiceRanges {
                let t = time.seconds
                let a = range.start.seconds
                let b = range.end.seconds
                var level = 1.0
                if t >= a && t <= b {
                    level = duckLevel
                } else if t > a - ramp && t < a {
                    level = 1 - (1 - duckLevel) * (t - (a - ramp)) / ramp
                } else if t > b && t < b + ramp {
                    level = duckLevel + (1 - duckLevel) * (t - b) / ramp
                }
                duck = min(duck, level)
            }
            gain *= duck
        }
        return gain
    }

    /// The moments where the loudness changes direction, in order, from the
    /// clip's start to its end. Between two neighbours it moves in a straight
    /// line.
    static func points(
        for clip: AudioClip, voiceRanges: [(start: MediaTime, end: MediaTime)]
    ) -> [Point] {
        let start = clip.start
        let end = clip.end
        var times: Set<MediaTime> = [start, end, start + clip.fadeIn, end - clip.fadeOut]
        if clip.ducksUnderVoice, clip.role == .music {
            for range in voiceRanges where range.start < end && range.end > start {
                times.formUnion([range.start - duckRamp, range.start, range.end, range.end + duckRamp])
            }
        }
        return times
            .filter { $0 >= start && $0 <= end }
            .sorted()
            .map { Point(time: $0, gain: gain(of: clip, at: $0, voiceRanges: voiceRanges)) }
    }
}

/// Finds the quiet stretches in a loudness curve.
enum SilenceDetector {
    /// - Parameters:
    ///   - envelope: loudness (0 to 1) of consecutive windows of sound.
    ///   - windowSeconds: length of each window.
    ///   - threshold: loudness below which a window counts as quiet.
    ///   - minimumSeconds: shorter quiet stretches are left alone.
    ///   - padding: quiet kept at each side of what remains, so words are not clipped.
    /// - Returns: start and end, in seconds, of each stretch to remove.
    static func silences(
        envelope: [Float], windowSeconds: Double, threshold: Float = 0.02,
        minimumSeconds: Double = 0.6, padding: Double = 0.15
    ) -> [(start: Double, end: Double)] {
        var result: [(start: Double, end: Double)] = []
        var runStart: Int?
        func close(_ endIndex: Int) {
            guard let first = runStart else { return }
            runStart = nil
            // A quiet run touching the very start or end needs no padding there.
            let start = Double(first) * windowSeconds + (first == 0 ? 0 : padding)
            let end = Double(endIndex) * windowSeconds - (endIndex == envelope.count ? 0 : padding)
            if end - start >= minimumSeconds {
                result.append((start, end))
            }
        }
        for (index, value) in envelope.enumerated() {
            if value < threshold {
                if runStart == nil { runStart = index }
            } else {
                close(index)
            }
        }
        close(envelope.count)
        return result
    }
}

/// One recognised word with its place in the sound.
struct CaptionWord: Equatable, Sendable {
    var text: String
    var start: Double
    var duration: Double
}

struct CaptionLine: Equatable, Sendable {
    var text: String
    var start: Double
    var end: Double
}

/// Groups recognised words into caption lines short enough to read.
enum CaptionBuilder {
    static func lines(from words: [CaptionWord], maxCharacters: Int = 32, maxGap: Double = 0.7) -> [CaptionLine] {
        var lines: [CaptionLine] = []
        var current: CaptionLine?
        for word in words {
            let text = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let wordEnd = word.start + max(word.duration, 0.05)
            if var line = current,
               word.start - line.end <= maxGap,
               line.text.count + 1 + text.count <= maxCharacters {
                line.text += " " + text
                line.end = max(line.end, wordEnd)
                current = line
            } else {
                if let line = current { lines.append(line) }
                current = CaptionLine(text: text, start: word.start, end: wordEnd)
            }
        }
        if let line = current { lines.append(line) }
        return lines
    }
}
