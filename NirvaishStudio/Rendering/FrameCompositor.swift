import AVFoundation
import CoreImage
import CoreVideo
import Foundation

/// An overlay ready to draw on one frame size, with the span of time it is
/// visible. One that does not move is placed once; an animated one keeps its
/// picture and is placed afresh for every frame.
struct RenderedOverlay {
    let overlay: Overlay
    /// Drawn at the reference size and centred on the origin. Nil for a
    /// video, whose picture is different in every frame.
    let base: CIImage?
    /// The track a video on top is read from.
    let video: CompositionBuilder.OverlayVideoSource?
    let referenceSize: Double
    let renderSize: CGSize
    /// Already in place, when the overlay has no animation.
    let fixed: CIImage?
    let start: CMTime
    let end: CMTime

    var isBehindVideo: Bool { overlay.isBehindVideo }

    init(overlay: Overlay, base: CIImage, renderSize: CGSize, start: CMTime, end: CMTime) {
        self.overlay = overlay
        self.base = base
        self.video = nil
        self.referenceSize = OverlayRenderer.referenceSize(of: overlay)
        self.renderSize = renderSize
        self.start = start
        self.end = end
        self.fixed = overlay.isAnimated ? nil : OverlayRenderer.place(
            base, state: overlay.baseState, referenceSize: OverlayRenderer.referenceSize(of: overlay),
            renderSize: renderSize
        )
    }

    init(
        overlay: Overlay, video: CompositionBuilder.OverlayVideoSource,
        renderSize: CGSize, start: CMTime, end: CMTime
    ) {
        self.overlay = overlay
        self.base = nil
        self.video = video
        self.referenceSize = OverlayRenderer.referenceSize(of: overlay)
        self.renderSize = renderSize
        self.start = start
        self.end = end
        self.fixed = nil
    }

    /// A title or picture as it looks at `time`. A video on top needs the
    /// frame from its track, so it draws nothing here.
    func image(at time: CMTime) -> CIImage {
        image(at: time, sourceFrame: { _ in nil }) ?? CIImage.empty()
    }

    /// The overlay as it looks at `time`, in its place on the frame.
    /// `sourceFrame` hands over the current picture of a video track; a
    /// video with no picture at this moment draws nothing.
    func image(at time: CMTime, sourceFrame: (CMPersistentTrackID) -> CVPixelBuffer?) -> CIImage? {
        if let fixed { return fixed }
        let local = MediaTime(time) - overlay.start
        if let video {
            guard let buffer = sourceFrame(video.trackID) else { return nil }
            let picture = OverlayRenderer.videoBase(
                CIImage(cvPixelBuffer: buffer), source: video, chromaKey: overlay.chromaKey,
                targetWidth: CGFloat(referenceSize) * renderSize.width
            )
            return OverlayRenderer.place(
                picture, state: overlay.state(at: local), referenceSize: referenceSize, renderSize: renderSize
            )
        }
        guard let base else { return nil }
        return OverlayRenderer.place(
            base, state: overlay.state(at: local), referenceSize: referenceSize, renderSize: renderSize
        )
    }
}

/// One video picture in a frame: which track supplies it, how it is placed
/// and how it is coloured.
struct FrameLayer {
    let trackID: CMPersistentTrackID
    /// Places the source in the frame, in AVFoundation's top-left coordinates.
    let transform: CGAffineTransform
    let look: ClipLook
    /// With Pan & Zoom: the positions the picture passes through, and the
    /// placement at each of them, in the same order.
    var path: MotionPath?
    var stopTransforms: [CGAffineTransform] = []
    /// When the clip plays, for timing the move.
    var start: CMTime = .zero
    var duration: CMTime = .zero
    var chromaKey: ChromaKey?

    /// Gives the layer a move. Zoom and shift enter a placement in a
    /// straight line, so blending the placements of two positions is the
    /// same as placing the blend of the positions.
    mutating func setMove(_ path: MotionPath, placements: [CGAffineTransform]) {
        guard path.stops.count == placements.count, placements.count > 1 else { return }
        self.path = path
        stopTransforms = placements
    }

    /// The placement at `time`, part-way through the move if there is one.
    /// Progress is counted on the clip's own time, from its start to its
    /// end, so the move always fits the clip's length.
    func placement(at time: CMTime) -> CGAffineTransform {
        guard let path, stopTransforms.count == path.stops.count, stopTransforms.count > 1,
              duration > .zero else { return transform }
        let progress = min(max((time - start).seconds / duration.seconds, 0), 1)
        let place = path.segment(at: progress)
        let from = stopTransforms[place.from]
        let to = stopTransforms[place.to]
        let amount = CGFloat(place.amount)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * amount }
        return CGAffineTransform(
            a: mix(from.a, to.a), b: mix(from.b, to.b),
            c: mix(from.c, to.c), d: mix(from.d, to.d),
            tx: mix(from.tx, to.tx), ty: mix(from.ty, to.ty)
        )
    }
}

/// Tells the compositor how to draw one stretch of the timeline: the video
/// layer (or, during a transition, the outgoing and incoming layers) and the
/// overlays that may appear during it.
final class FrameInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    /// One layer normally; two (outgoing, then incoming) during a transition.
    let layers: [FrameLayer]
    let transition: TransitionKind?
    let overlays: [RenderedOverlay]

    init(
        timeRange: CMTimeRange,
        layers: [FrameLayer],
        transition: TransitionKind?,
        overlays: [RenderedOverlay]
    ) {
        self.timeRange = timeRange
        self.layers = layers
        self.transition = transition
        self.overlays = overlays
        // The main picture, and any video placed on top during this stretch.
        var tracks = layers.map(\.trackID)
        for overlay in overlays {
            if let trackID = overlay.video?.trackID, !tracks.contains(trackID) {
                tracks.append(trackID)
            }
        }
        self.requiredSourceTrackIDs = tracks.map { NSNumber(value: $0) }
        super.init()
    }
}

enum FrameCompositorError: Error {
    case missingInstruction
    case noOutputBuffer
}

/// Colour looks and adjustments, applied to a clip's picture before it is
/// placed in the frame.
enum LookRenderer {
    static func apply(_ look: ClipLook, to image: CIImage) -> CIImage {
        guard !look.isDefault else { return image }
        let extent = image.extent
        var result = image
        if let name = look.filter.coreImageName {
            result = look.filter == .sepia
                ? result.applyingFilter(name, parameters: [kCIInputIntensityKey: 0.8])
                : result.applyingFilter(name)
        }
        if look.exposure != 0 {
            result = result.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: look.exposure])
        }
        if look.brightness != 0 || look.contrast != 1 || look.saturation != 1 {
            result = result.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: look.brightness,
                kCIInputContrastKey: look.contrast,
                kCIInputSaturationKey: look.saturation,
            ])
        }
        if look.temperature != 0 {
            // Warmer lifts red and lowers blue; cooler does the opposite.
            let shift = CGFloat(look.temperature) * 0.2
            result = result.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1 + shift, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1 - shift, w: 0),
            ])
        }
        if look.sharpness > 0 {
            result = result.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: look.sharpness * 1.5])
        }
        if look.vignette > 0 {
            result = result.applyingFilter("CIVignette", parameters: [
                kCIInputIntensityKey: look.vignette * 2,
                kCIInputRadiusKey: 1.5,
            ])
        }
        return result.cropped(to: extent)
    }
}

/// Draws every frame of the preview and of the export: black background, the
/// video placed in the canvas with its look, transitions between clips, then
/// titles and pictures on top. Because one class draws both, what is exported
/// is what was previewed.
final class FrameCompositor: NSObject, AVVideoCompositing {
    private let renderQueue = DispatchQueue(label: "com.nirvaish.studio.compositor")
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        // Sizes are read from each request, so there is nothing to keep.
    }

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        renderQueue.async { [colorSpace] in
            guard let instruction = request.videoCompositionInstruction as? FrameInstruction else {
                request.finish(with: FrameCompositorError.missingInstruction)
                return
            }
            guard let output = request.renderContext.newPixelBuffer() else {
                request.finish(with: FrameCompositorError.noOutputBuffer)
                return
            }
            let size = request.renderContext.size
            let frame = CGRect(origin: .zero, size: size)
            let time = request.compositionTime

            // Black, then anything placed behind the video.
            var background = CIImage(color: .black).cropped(to: frame)
            for overlay in instruction.overlays
            where overlay.isBehindVideo && time >= overlay.start && time < overlay.end {
                guard let drawn = overlay.image(at: time, sourceFrame: { request.sourceFrame(byTrackID: $0) }) else { continue }
                background = drawn.composited(over: background).cropped(to: frame)
            }

            func picture(_ layer: FrameLayer) -> CIImage {
                guard let buffer = request.sourceFrame(byTrackID: layer.trackID) else { return background }
                var source = CIImage(cvPixelBuffer: buffer)
                if let key = layer.chromaKey {
                    // Decided on the original colours, before any look.
                    source = ChromaKeyRenderer.apply(key, to: source)
                }
                source = LookRenderer.apply(layer.look, to: source)
                let transform = Self.coreImageTransform(
                    layer.placement(at: time), sourceHeight: source.extent.height, renderHeight: size.height
                )
                return source.transformed(by: transform).cropped(to: frame).composited(over: background)
            }

            var image: CIImage
            if let kind = instruction.transition, instruction.layers.count >= 2 {
                let length = instruction.timeRange.duration.seconds
                let elapsed = (time - instruction.timeRange.start).seconds
                let progress = length > 0 ? min(max(elapsed / length, 0), 1) : 1
                image = Self.blend(
                    kind, from: picture(instruction.layers[0]), to: picture(instruction.layers[1]),
                    progress: CGFloat(progress), frame: frame
                )
            } else if let layer = instruction.layers.first {
                image = picture(layer)
            } else {
                image = background
            }

            for overlay in instruction.overlays
            where !overlay.isBehindVideo && time >= overlay.start && time < overlay.end {
                guard let drawn = overlay.image(at: time, sourceFrame: { request.sourceFrame(byTrackID: $0) }) else { continue }
                image = drawn.composited(over: image)
            }

            OverlayRenderer.ciContext.render(
                image.cropped(to: frame), to: output, bounds: frame, colorSpace: colorSpace
            )
            request.finish(withComposedVideoFrame: output)
        }
    }

    func cancelAllPendingVideoCompositionRequests() {
        // Requests are short and finish on their own.
    }

    /// One frame of a transition. `progress` runs from 0 (only the outgoing
    /// picture) to 1 (only the incoming one).
    static func blend(
        _ kind: TransitionKind, from outgoing: CIImage, to incoming: CIImage, progress: CGFloat, frame: CGRect
    ) -> CIImage {
        func dissolve(_ first: CIImage, _ second: CIImage, _ amount: CGFloat) -> CIImage {
            first.applyingFilter("CIDissolveTransition", parameters: [
                kCIInputTargetImageKey: second,
                kCIInputTimeKey: min(max(amount, 0), 1),
            ]).cropped(to: frame)
        }
        func through(_ color: CIColor) -> CIImage {
            let flat = CIImage(color: color).cropped(to: frame)
            return progress < 0.5
                ? dissolve(outgoing, flat, progress * 2)
                : dissolve(flat, incoming, progress * 2 - 1)
        }
        switch kind {
        case .crossfade:
            return dissolve(outgoing, incoming, progress)
        case .fadeBlack:
            return through(.black)
        case .fadeWhite:
            return through(.white)
        case .slide:
            // The incoming picture pushes the outgoing one off to the left.
            let out = outgoing.transformed(by: CGAffineTransform(translationX: -progress * frame.width, y: 0))
            let entering = incoming.transformed(by: CGAffineTransform(translationX: (1 - progress) * frame.width, y: 0))
            return entering.composited(over: out).cropped(to: frame)
        case .wipe:
            // The incoming picture is revealed from the left edge.
            let revealed = CGRect(x: frame.minX, y: frame.minY, width: frame.width * progress, height: frame.height)
            return incoming.cropped(to: revealed).composited(over: outgoing).cropped(to: frame)
        case .zoom:
            // The outgoing picture grows as it dissolves.
            let scale = 1 + progress * 0.6
            let grow = CGAffineTransform(translationX: -frame.midX, y: -frame.midY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: frame.midX, y: frame.midY))
            return dissolve(outgoing.transformed(by: grow).cropped(to: frame), incoming, progress)
        }
    }

    /// AVFoundation places video with the origin at the top-left; Core Image
    /// uses the bottom-left. This wraps a top-left transform so it can be
    /// applied to a Core Image image: flip the source, apply, flip the result.
    static func coreImageTransform(
        _ transform: CGAffineTransform, sourceHeight: CGFloat, renderHeight: CGFloat
    ) -> CGAffineTransform {
        let flipSource = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: sourceHeight)
        let flipResult = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: renderHeight)
        return flipSource.concatenating(transform).concatenating(flipResult)
    }
}
