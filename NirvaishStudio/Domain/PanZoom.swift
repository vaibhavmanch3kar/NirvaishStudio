import CoreGraphics
import Foundation

// Pan & Zoom: the rules for moving and enlarging a clip's picture over its
// length. Everything here is plain arithmetic on fractions of the canvas, so
// the preview, the export, the thumbnails and the tests share one answer, at
// any resolution, and the same rules can be carried to other platforms.

/// How a move gathers and loses speed between two positions.
enum MotionEasing: String, Codable, CaseIterable, Identifiable, Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linear: return "Steady"
        case .easeIn: return "Slow start"
        case .easeOut: return "Slow finish"
        case .easeInOut: return "Slow start and finish"
        }
    }

    /// The share of the distance covered when `time` (0 to 1) of the move
    /// has passed.
    func value(_ time: Double) -> Double {
        let x = min(max(time, 0), 1)
        switch self {
        case .linear: return x
        case .easeIn: return x * x
        case .easeOut: return 1 - (1 - x) * (1 - x)
        case .easeInOut: return x * x * (3 - 2 * x)
        }
    }

    /// The curve a move follows when it is played backwards.
    var reversed: MotionEasing {
        switch self {
        case .easeIn: return .easeOut
        case .easeOut: return .easeIn
        case .linear, .easeInOut: return self
        }
    }
}

/// The part of an easing curve that one stretch of movement follows. A whole
/// stretch runs from 0 to 1. When a clip is split in the middle of a
/// stretch, each half keeps its own part of the curve, so the picture moves
/// exactly as it did before the cut.
struct EasingSpan: Codable, Equatable, Sendable {
    var easing: MotionEasing = .linear
    var from: Double = 0
    var to: Double = 1

    func value(_ time: Double) -> Double {
        let x = min(max(time, 0), 1)
        let low = easing.value(from)
        let high = easing.value(to)
        guard abs(high - low) > 1e-9 else { return x }
        return (easing.value(from + (to - from) * x) - low) / (high - low)
    }

    /// The stretch from `start` to `end` of this one (both 0 to 1).
    func part(_ start: Double, _ end: Double) -> EasingSpan {
        EasingSpan(easing: easing, from: from + (to - from) * start, to: from + (to - from) * end)
    }

    var reversed: EasingSpan {
        EasingSpan(easing: easing.reversed, from: 1 - to, to: 1 - from)
    }

    func clamped() -> EasingSpan {
        let low = min(max(from.isFinite ? from : 0, 0), 1)
        let high = min(max(to.isFinite ? to : 1, 0), 1)
        return high > low ? EasingSpan(easing: easing, from: low, to: high) : EasingSpan(easing: easing)
    }
}

/// One framing of a clip's picture: how much it is enlarged on top of fit or
/// fill, and how far it is shifted, as fractions of the canvas (positive is
/// right and down).
struct FrameBox: Codable, Equatable, Sendable {
    var zoom: Double = 1
    var offsetX: Double = 0
    var offsetY: Double = 0

    static func blend(_ a: FrameBox, _ b: FrameBox, _ amount: Double) -> FrameBox {
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * amount }
        return FrameBox(zoom: mix(a.zoom, b.zoom), offsetX: mix(a.offsetX, b.offsetX), offsetY: mix(a.offsetY, b.offsetY))
    }

    func clamped() -> FrameBox {
        func safe(_ value: Double, _ fallback: Double) -> Double { value.isFinite ? value : fallback }
        return FrameBox(
            zoom: min(max(safe(zoom, 1), ClipFraming.zoomRange.lowerBound), ClipFraming.zoomRange.upperBound),
            offsetX: min(max(safe(offsetX, 0), ClipFraming.offsetRange.lowerBound), ClipFraming.offsetRange.upperBound),
            offsetY: min(max(safe(offsetY, 0), ClipFraming.offsetRange.lowerBound), ClipFraming.offsetRange.upperBound)
        )
    }

    /// The zoom as people read it: 100% is the picture as fit or fill put it.
    var percent: Int { Int((zoom * 100).rounded()) }
}

extension ClipFraming {
    /// The framing's zoom and shift. With Pan & Zoom this is the Start
    /// position.
    var box: FrameBox {
        get { FrameBox(zoom: zoom, offsetX: offsetX, offsetY: offsetY) }
        set {
            zoom = newValue.zoom
            offsetX = newValue.offsetX
            offsetY = newValue.offsetY
        }
    }
}

/// An extra position between Start and End.
struct MotionKeyframe: Codable, Equatable, Sendable {
    /// Where in the clip, from 0 (its start) to 1 (its end).
    var position: Double
    var box: FrameBox
    /// How the movement from here to the next position runs.
    var ease = EasingSpan()
}

/// Pan & Zoom for one clip (often called a Ken Burns move). The clip's own
/// framing is the Start position; this holds the End position and how the
/// picture gets there. A clip without one keeps the same framing throughout,
/// which is what linked Start and End positions mean.
///
/// Positions are fractions of the clip's length, so the move always fits the
/// clip: a longer clip moves more slowly, a faster or trimmed one more
/// quickly.
struct ClipMotion: Codable, Equatable, Sendable {
    var endZoom: Double = 1.3
    var endOffsetX: Double = 0
    var endOffsetY: Double = 0
    /// How the movement away from the Start position runs.
    var ease = EasingSpan()
    /// The part of the clip the movement takes, as fractions of its length.
    /// Before it the picture holds the Start position, after it the End.
    var moveStart: Double = 0
    var moveEnd: Double = 1
    /// Extra positions on the way, in the keyframe mode.
    var keyframes: [MotionKeyframe] = []

    static let mostKeyframes = 24
    /// Two positions closer than this share one moment.
    static let positionTolerance = 0.004

    enum CodingKeys: String, CodingKey {
        case endZoom, endOffsetX, endOffsetY, ease, moveStart, moveEnd, keyframes
    }

    var end: FrameBox {
        get { FrameBox(zoom: endZoom, offsetX: endOffsetX, offsetY: endOffsetY) }
        set {
            endZoom = newValue.zoom
            endOffsetX = newValue.offsetX
            endOffsetY = newValue.offsetY
        }
    }

    func clamped() -> ClipMotion {
        var copy = self
        copy.end = end.clamped()
        copy.ease = ease.clamped()
        let low = min(max(moveStart.isFinite ? moveStart : 0, 0), 0.99)
        let high = min(max(moveEnd.isFinite ? moveEnd : 1, 0.01), 1)
        copy.moveStart = low
        copy.moveEnd = max(high, low + 0.01)
        copy.keyframes = keyframes
            .filter { $0.position.isFinite }
            .map { MotionKeyframe(position: min(max($0.position, 0), 1), box: $0.box.clamped(), ease: $0.ease.clamped()) }
            .sorted { $0.position < $1.position }
        if copy.keyframes.count > Self.mostKeyframes {
            copy.keyframes = Array(copy.keyframes.prefix(Self.mostKeyframes))
        }
        return copy
    }
}

extension ClipMotion {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        endZoom = try container.decodeIfPresent(Double.self, forKey: .endZoom) ?? 1.3
        endOffsetX = try container.decodeIfPresent(Double.self, forKey: .endOffsetX) ?? 0
        endOffsetY = try container.decodeIfPresent(Double.self, forKey: .endOffsetY) ?? 0
        // Added in format 7. Before it a move was steady and took the whole clip.
        ease = try container.decodeIfPresent(EasingSpan.self, forKey: .ease) ?? EasingSpan()
        moveStart = try container.decodeIfPresent(Double.self, forKey: .moveStart) ?? 0
        moveEnd = try container.decodeIfPresent(Double.self, forKey: .moveEnd) ?? 1
        keyframes = try container.decodeIfPresent([MotionKeyframe].self, forKey: .keyframes) ?? []
    }
}

/// The positions a clip's picture passes through, in order. Before the first
/// and after the last it holds still.
struct MotionPath: Equatable, Sendable {
    struct Stop: Equatable, Sendable {
        /// Where in the clip, from 0 to 1.
        var position: Double
        var box: FrameBox
        /// How the movement from here to the next stop runs.
        var ease = EasingSpan()
    }

    var stops: [Stop]

    init(stops: [Stop]) {
        self.stops = stops
    }

    init(start: FrameBox, motion: ClipMotion?) {
        guard let motion else {
            stops = [Stop(position: 0, box: start)]
            return
        }
        var all = [Stop(position: motion.moveStart, box: start, ease: motion.ease)]
        all += motion.keyframes.map { Stop(position: $0.position, box: $0.box, ease: $0.ease) }
        all.append(Stop(position: motion.moveEnd, box: motion.end))
        // A stable sort: positions at the same moment keep their order.
        stops = all.enumerated()
            .sorted { $0.element.position == $1.element.position ? $0.offset < $1.offset : $0.element.position < $1.element.position }
            .map(\.element)
    }

    /// Whether the picture is anywhere different at any moment.
    var isMoving: Bool {
        guard let first = stops.first else { return false }
        return stops.contains { $0.box != first.box }
    }

    /// The two stops the moment `progress` (0 to 1 of the clip) lies
    /// between, and how far from the first to the second the picture has
    /// got, after easing.
    func segment(at progress: Double) -> (from: Int, to: Int, amount: Double) {
        guard let first = stops.first, let last = stops.last else { return (0, 0, 0) }
        if stops.count < 2 || progress <= first.position { return (0, 0, 0) }
        if progress >= last.position { return (stops.count - 1, stops.count - 1, 0) }
        for index in 1..<stops.count where progress <= stops[index].position {
            let from = stops[index - 1]
            let span = stops[index].position - from.position
            guard span > 1e-9 else { return (index, index, 0) }
            return (index - 1, index, from.ease.value((progress - from.position) / span))
        }
        return (stops.count - 1, stops.count - 1, 0)
    }

    func box(at progress: Double) -> FrameBox {
        guard !stops.isEmpty else { return FrameBox() }
        let place = segment(at: progress)
        return FrameBox.blend(stops[place.from].box, stops[place.to].box, place.amount)
    }

    /// The Start position and the motion that give this path. A path that
    /// never moves needs no motion.
    var settings: (start: FrameBox, motion: ClipMotion?) {
        guard let first = stops.first, let last = stops.last else { return (FrameBox(), nil) }
        guard isMoving, stops.count > 1 else { return (first.box, nil) }
        var motion = ClipMotion()
        motion.end = last.box
        motion.ease = first.ease
        motion.moveStart = first.position
        motion.moveEnd = last.position
        motion.keyframes = stops.dropFirst().dropLast().map {
            MotionKeyframe(position: $0.position, box: $0.box, ease: $0.ease)
        }
        return (first.box, motion)
    }

    /// As `settings`, but keeps every stop even when the picture never
    /// moves, for a path whose positions are still being set.
    var settingsKeepingStops: (start: FrameBox, motion: ClipMotion?) {
        guard let first = stops.first, let last = stops.last, stops.count > 1 else {
            return (stops.first?.box ?? FrameBox(), nil)
        }
        var motion = ClipMotion()
        motion.end = last.box
        motion.ease = first.ease
        motion.moveStart = first.position
        motion.moveEnd = last.position
        motion.keyframes = stops.dropFirst().dropLast().map {
            MotionKeyframe(position: $0.position, box: $0.box, ease: $0.ease)
        }
        return (first.box, motion)
    }

    /// Adds a stop at `position`, holding the framing the picture already
    /// has there, so the movement is unchanged. Returns its index, or nil if
    /// the position is not strictly between the first and last stops or
    /// another stop is already there.
    mutating func insertStop(at position: Double) -> Int? {
        guard let first = stops.first, let last = stops.last, stops.count > 1,
              position > first.position + ClipMotion.positionTolerance,
              position < last.position - ClipMotion.positionTolerance,
              !stops.contains(where: { abs($0.position - position) <= ClipMotion.positionTolerance }),
              let next = stops.firstIndex(where: { $0.position > position }), next > 0 else { return nil }
        let before = stops[next - 1]
        let span = stops[next].position - before.position
        let share = span > 1e-9 ? min(max((position - before.position) / span, 0), 1) : 0
        let held = box(at: position)
        stops[next - 1].ease = before.ease.part(0, share)
        stops.insert(Stop(position: position, box: held, ease: before.ease.part(share, 1)), at: next)
        return next
    }

    /// The paths of the two halves when the clip is cut at `fraction` of its
    /// length. Played one after the other they move exactly as this one.
    func split(at fraction: Double) -> (first: MotionPath, second: MotionPath) {
        let cut = min(max(fraction, 0.0001), 0.9999)
        let atCut = box(at: cut)
        let before = stops.filter { $0.position < cut }
        let after = stops.filter { $0.position >= cut }
        var first = before.map { Stop(position: $0.position / cut, box: $0.box, ease: $0.ease) }
        var second = after.map { Stop(position: ($0.position - cut) / (1 - cut), box: $0.box, ease: $0.ease) }
        if let last = before.last, let next = after.first {
            // The cut falls inside the stretch from `last` to `next`.
            let span = next.position - last.position
            let share = span > 1e-9 ? min(max((cut - last.position) / span, 0), 1) : 1
            first[first.count - 1].ease = last.ease.part(0, share)
            first.append(Stop(position: 1, box: atCut))
            if share < 1 - 1e-9 {
                second.insert(Stop(position: 0, box: atCut, ease: last.ease.part(share, 1)), at: 0)
            }
        }
        if first.isEmpty { first = [Stop(position: 0, box: atCut)] }
        if second.isEmpty { second = [Stop(position: 0, box: atCut)] }
        return (MotionPath(stops: first), MotionPath(stops: second))
    }

    /// The same movement played backwards.
    var reversed: MotionPath {
        var result: [Stop] = []
        for index in stops.indices.reversed() {
            // A stretch keeps its curve, turned round, and now begins at
            // what was its far end.
            let ease = index > 0 ? stops[index - 1].ease.reversed : EasingSpan()
            result.append(Stop(position: 1 - stops[index].position, box: stops[index].box, ease: ease))
        }
        return MotionPath(stops: result)
    }

    /// The first and last positions exchanged; timing and anything between
    /// them stay.
    var swappingEnds: MotionPath {
        guard stops.count > 1 else { return self }
        var copy = self
        let first = copy.stops[0].box
        copy.stops[0].box = copy.stops[copy.stops.count - 1].box
        copy.stops[copy.stops.count - 1].box = first
        return copy
    }
}

extension Clip {
    var motionPath: MotionPath { MotionPath(start: framing.box, motion: motion) }

    /// How far through the clip the moment `offset` after its start is.
    func motionProgress(atTimelineOffset offset: MediaTime) -> Double {
        guard duration > .zero else { return 0 }
        return min(max(Double(offset.ticks) / Double(duration.ticks), 0), 1)
    }

    /// The framing on show `offset` after the clip's start.
    func box(atTimelineOffset offset: MediaTime) -> FrameBox {
        motionPath.box(at: motionProgress(atTimelineOffset: offset))
    }
}

/// How a clip's picture sits in the canvas: the shapes of both, and whether
/// the picture is fitted inside or fills it.
struct PictureGeometry: Equatable, Sendable {
    /// Width divided by height of the picture as it is shown (after turns).
    var pictureAspect: Double
    var canvasAspect: Double
    var mode: ClipFraming.Mode

    init(pictureAspect: Double, canvasAspect: Double, mode: ClipFraming.Mode) {
        self.pictureAspect = pictureAspect > 0 && pictureAspect.isFinite ? pictureAspect : 1
        self.canvasAspect = canvasAspect > 0 && canvasAspect.isFinite ? canvasAspect : 1
        self.mode = mode
    }

    init(pixelWidth: Int, pixelHeight: Int, framing: ClipFraming, canvasAspect: Double) {
        let turned = ((framing.quarterTurns % 2) + 2) % 2 == 1
        let width = Double(max(turned ? pixelHeight : pixelWidth, 1))
        let height = Double(max(turned ? pixelWidth : pixelHeight, 1))
        self.init(pictureAspect: width / height, canvasAspect: canvasAspect, mode: framing.mode)
    }

    /// Width and height of the picture as fractions of the canvas.
    func size(zoom: Double) -> (width: Double, height: Double) {
        let wider = pictureAspect >= canvasAspect
        let fitted: (Double, Double) = wider
            ? (1, canvasAspect / pictureAspect)
            : (pictureAspect / canvasAspect, 1)
        let filled: (Double, Double) = wider
            ? (pictureAspect / canvasAspect, 1)
            : (1, canvasAspect / pictureAspect)
        let base = mode == .fit ? fitted : filled
        return (base.0 * zoom, base.1 * zoom)
    }

    /// How far the picture may be shifted each way. Where it is larger than
    /// the canvas it may move until its edge reaches the canvas edge, so no
    /// gap opens; where it is smaller it may move until it touches the edge,
    /// so it never leaves the frame.
    func offsetLimits(zoom: Double) -> (x: Double, y: Double) {
        let picture = size(zoom: zoom)
        return (abs(picture.width - 1) / 2, abs(picture.height - 1) / 2)
    }

    func clamped(_ box: FrameBox) -> FrameBox {
        var result = box.clamped()
        let limit = offsetLimits(zoom: result.zoom)
        result.offsetX = min(max(result.offsetX, -limit.x), limit.x)
        result.offsetY = min(max(result.offsetY, -limit.y), limit.y)
        return result.clamped()
    }

    func clamped(_ motion: ClipMotion) -> ClipMotion {
        var result = motion.clamped()
        result.end = clamped(result.end)
        result.keyframes = result.keyframes.map {
            MotionKeyframe(position: $0.position, box: clamped($0.box), ease: $0.ease)
        }
        return result
    }

    /// The box after a pinch and a drag. `magnification` multiplies the zoom
    /// and the picture grows about the point (`focusX`, `focusY`) of the
    /// canvas, so what is under the fingers stays there; `dx` and `dy` shift
    /// it, all in fractions of the canvas.
    func adjusted(
        _ box: FrameBox, magnification: Double, focusX: Double, focusY: Double, dx: Double, dy: Double
    ) -> FrameBox {
        let wanted = box.zoom * (magnification.isFinite && magnification > 0 ? magnification : 1)
        let zoom = min(max(wanted, ClipFraming.zoomRange.lowerBound), ClipFraming.zoomRange.upperBound)
        let ratio = box.zoom > 0 ? zoom / box.zoom : 1
        let centreX = focusX + (0.5 + box.offsetX - focusX) * ratio + dx
        let centreY = focusY + (0.5 + box.offsetY - focusY) * ratio + dy
        return clamped(FrameBox(zoom: zoom, offsetX: centreX - 0.5, offsetY: centreY - 0.5))
    }

    /// The part of the picture that is on screen with this box, as a
    /// rectangle inside the picture (0 to 1 each way, origin at the top
    /// left). Drawn on the Start and End thumbnails.
    func visiblePart(_ box: FrameBox) -> CGRect {
        let picture = size(zoom: box.zoom)
        guard picture.width > 0, picture.height > 0 else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        let left = 0.5 + box.offsetX - picture.width / 2
        let top = 0.5 + box.offsetY - picture.height / 2
        let x0 = max(left, 0)
        let y0 = max(top, 0)
        let x1 = min(left + picture.width, 1)
        let y1 = min(top + picture.height, 1)
        guard x1 > x0, y1 > y0 else { return .zero }
        return CGRect(
            x: (x0 - left) / picture.width, y: (y0 - top) / picture.height,
            width: (x1 - x0) / picture.width, height: (y1 - y0) / picture.height
        )
    }
}

/// Ready-made moves.
enum PanZoomPreset: String, CaseIterable, Identifiable, Sendable {
    case slowZoom
    case quickZoomIn
    case quickZoomOut
    case centerZoom
    case panLeft
    case panRight
    case panUp
    case panDown
    case diagonal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slowZoom: return "Slow cinematic zoom"
        case .quickZoomIn: return "Quick zoom in"
        case .quickZoomOut: return "Quick zoom out"
        case .centerZoom: return "Centre zoom"
        case .panLeft: return "Pan left"
        case .panRight: return "Pan right"
        case .panUp: return "Pan up"
        case .panDown: return "Pan down"
        case .diagonal: return "Diagonal pan"
        }
    }

    /// A quick move takes this long, or the whole clip if it is shorter.
    static let quickSeconds = 0.6
    static let panZoom = 1.4

    /// The Start position and motion the preset gives a clip of this shape
    /// and length.
    func settings(geometry: PictureGeometry, clipSeconds: Double) -> (start: FrameBox, motion: ClipMotion) {
        var start = FrameBox()
        var motion = ClipMotion(endZoom: 1, endOffsetX: 0, endOffsetY: 0)
        let quickShare = clipSeconds > 0 ? min(max(Self.quickSeconds / clipSeconds, 0.01), 1) : 1
        func pan(x: Double, y: Double) {
            // The camera moves one way, so the picture moves the other.
            let limit = geometry.offsetLimits(zoom: Self.panZoom)
            start = FrameBox(zoom: Self.panZoom, offsetX: x * limit.x, offsetY: y * limit.y)
            motion.end = FrameBox(zoom: Self.panZoom, offsetX: -x * limit.x, offsetY: -y * limit.y)
            motion.ease = EasingSpan(easing: .easeInOut)
        }
        switch self {
        case .slowZoom:
            motion.end = FrameBox(zoom: 1.2)
            motion.ease = EasingSpan(easing: .easeInOut)
        case .quickZoomIn:
            motion.end = FrameBox(zoom: 1.6)
            motion.ease = EasingSpan(easing: .easeOut)
            motion.moveEnd = quickShare
        case .quickZoomOut:
            start = FrameBox(zoom: 1.6)
            motion.end = FrameBox(zoom: 1)
            motion.ease = EasingSpan(easing: .easeOut)
            motion.moveEnd = quickShare
        case .centerZoom:
            motion.end = FrameBox(zoom: 1.5)
        case .panLeft: pan(x: -1, y: 0)
        case .panRight: pan(x: 1, y: 0)
        case .panUp: pan(x: 0, y: -1)
        case .panDown: pan(x: 0, y: 1)
        case .diagonal: pan(x: 1, y: 1)
        }
        return (geometry.clamped(start), geometry.clamped(motion))
    }
}
