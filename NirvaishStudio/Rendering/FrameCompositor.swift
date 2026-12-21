import AVFoundation
import CoreImage
import CoreVideo
import Foundation

/// An overlay ready to draw: already scaled, rotated and placed for one frame
/// size, with the span of time it is visible.
struct RenderedOverlay {
    let image: CIImage
    let start: CMTime
    let end: CMTime
}

/// Tells the compositor how to draw one stretch of the timeline: which video
/// track supplies the picture, how to fit it into the frame, and which
/// overlays may appear during it.
final class FrameInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    let sourceTrackID: CMPersistentTrackID
    /// Fits the source into the frame, in AVFoundation's top-left coordinates.
    let sourceTransform: CGAffineTransform
    let overlays: [RenderedOverlay]

    init(
        timeRange: CMTimeRange,
        sourceTrackID: CMPersistentTrackID,
        sourceTransform: CGAffineTransform,
        overlays: [RenderedOverlay]
    ) {
        self.timeRange = timeRange
        self.sourceTrackID = sourceTrackID
        self.sourceTransform = sourceTransform
        self.overlays = overlays
        self.requiredSourceTrackIDs = [NSNumber(value: sourceTrackID)]
        super.init()
    }
}

enum FrameCompositorError: Error {
    case missingInstruction
    case noOutputBuffer
}

/// Draws every frame of the preview and of the export: black background, the
/// video fitted into the canvas, then titles and pictures on top. Because one
/// class draws both, what is exported is what was previewed.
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
            var image = CIImage(color: .black).cropped(to: frame)

            if let source = request.sourceFrame(byTrackID: instruction.sourceTrackID) {
                let sourceImage = CIImage(cvPixelBuffer: source)
                let transform = Self.coreImageTransform(
                    instruction.sourceTransform,
                    sourceHeight: sourceImage.extent.height,
                    renderHeight: size.height
                )
                image = sourceImage.transformed(by: transform).composited(over: image)
            }

            let time = request.compositionTime
            for overlay in instruction.overlays where time >= overlay.start && time < overlay.end {
                image = overlay.image.composited(over: image)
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
