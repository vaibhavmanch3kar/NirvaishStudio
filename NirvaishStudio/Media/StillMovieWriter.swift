import AVFoundation
import CoreGraphics
import Foundation
import ImageIO

enum StillMovieError: LocalizedError {
    case unreadable
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "That photo could not be read."
        case .failed(let reason):
            return "The photo could not be prepared for the video row. \(reason)"
        }
    }
}

/// Writes a short video that shows one photo, so the photo can sit on the
/// main video row and be trimmed, split, panned and zoomed like any clip.
/// The clip then holds that one picture for as long as it is asked to.
enum StillMovieWriter {
    /// The longest side the video keeps. Enough to zoom into on a 4K export
    /// without holding a camera-sized picture in memory.
    static let longestSide = 2160

    /// The pixel size the video of a photo gets: no side longer than
    /// `longest`, both sides even (the encoder needs that), shape kept.
    static func videoSize(forImageWidth width: Int, height: Int, longest: Int = longestSide) -> (width: Int, height: Int) {
        guard width > 0, height > 0 else { return (2, 2) }
        let scale = min(1, Double(longest) / Double(max(width, height)))
        func even(_ value: Double) -> Int { max(2, Int((value / 2).rounded()) * 2) }
        return (even(Double(width) * scale), even(Double(height) * scale))
    }

    static func write(imageAt source: URL, to destination: URL, seconds: Double = 1) async throws {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw StillMovieError.unreadable
        }
        // Reads the photo no larger than needed, turned upright.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary) else {
            throw StillMovieError.unreadable
        }
        try await write(image: image, to: destination, seconds: seconds)
    }

    static func write(image: CGImage, to destination: URL, seconds: Double = 1) async throws {
        let size = videoSize(forImageWidth: image.width, height: image.height)
        let fps: Int32 = 30
        try? FileManager.default.removeItem(at: destination)
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height,
            ]
        )
        guard writer.canAdd(input) else { throw StillMovieError.failed("The video could not be set up.") }
        writer.add(input)
        guard writer.startWriting() else {
            throw StillMovieError.failed(writer.error?.localizedDescription ?? "")
        }
        writer.startSession(atSourceTime: .zero)
        // If anything below fails, stop the writer and remove what it wrote.
        var finished = false
        defer {
            if !finished {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: writer.outputURL)
            }
        }

        let buffer = try pixelBuffer(of: image, width: size.width, height: size.height)
        let frameCount = max(2, Int((seconds * Double(fps)).rounded()))
        for frame in 0..<frameCount {
            // A simulator's encoder can take minutes to start the first time.
            let deadline = Date().addingTimeInterval(300)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 20_000_000)
                if writer.status == .failed {
                    throw StillMovieError.failed(writer.error?.localizedDescription ?? "")
                }
                if Date() > deadline { throw StillMovieError.failed("The encoder did not start.") }
            }
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps)) else {
                throw StillMovieError.failed(writer.error?.localizedDescription ?? "")
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frameCount), timescale: fps))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw StillMovieError.failed(writer.error?.localizedDescription ?? "")
        }
        finished = true
    }

    private static func pixelBuffer(of image: CGImage, width: Int, height: Int) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
        CVPixelBufferCreate(
            kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
            attributes as CFDictionary, &created
        )
        guard let buffer = created else { throw StillMovieError.failed("Not enough memory for the photo.") }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else {
            throw StillMovieError.failed("The photo could not be drawn.")
        }
        // Black behind a photo with see-through parts.
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
