#if DEBUG
import AVFoundation
import UIKit

/// Help for the automated UI tests. It exists in debug builds only and does
/// nothing unless the app is launched with "-uiTesting", which only the UI
/// tests do. Release builds contain none of it.
///
/// The system photo and file pickers cannot be driven reliably by a test, so
/// with "-uiTestSeed" the app makes a small project out of generated media
/// (two solid-colour videos, a picture, a title and a tone), using the same
/// importer the pickers hand their files to.
@MainActor
enum UITestSupport {
    static let seedName = "Demo"
    static let seedFailedName = "Seed failed"

    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static var isActive: Bool { arguments.contains("-uiTesting") }

    /// A store of its own, so the tests never see or touch real projects.
    static func makeStoreURL() -> URL? {
        guard isActive else { return nil }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestProjects", isDirectory: true)
        if !arguments.contains("-uiTestKeep") {
            try? FileManager.default.removeItem(at: root)
        }
        return root
    }

    static func seedIfAsked(_ store: ProjectStore) async {
        guard isActive, arguments.contains("-uiTestSeed") else { return }
        guard !store.summaries.contains(where: { $0.name == seedName }) else { return }
        do {
            try await seed(store)
        } catch {
            NSLog("UI test seed failed: %@", String(describing: error))
            _ = try? store.create(name: seedFailedName, canvas: .landscape16x9, frameRate: 30)
        }
    }

    private static func seed(_ store: ProjectStore) async throws {
        var project = Project(name: seedName, canvas: .landscape16x9, frameRate: 30)
        let mediaDirectory = store.mediaDirectory(for: project.id)
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestSeed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        // Two three-second videos.
        let colours: [(String, UIColor)] = [
            ("Blue clip", UIColor(red: 0.10, green: 0.30, blue: 0.75, alpha: 1)),
            ("Orange clip", UIColor(red: 0.90, green: 0.45, blue: 0.10, alpha: 1)),
        ]
        for (name, colour) in colours {
            let url = scratch.appendingPathComponent("\(name).mov")
            if name == "Blue clip", arguments.contains("-uiTestPattern") {
                // Only when asked for: a picture with something to see, so
                // that zooming and moving it shows.
                try await StillMovieWriter.write(image: patternImage(width: 640, height: 360), to: url, seconds: 3)
            } else {
                try await writeVideo(to: url, width: 640, height: 360, seconds: 3, colour: colour)
            }
            let media = try await MediaImporter.importVideo(at: url, originalName: name, into: mediaDirectory)
            project.media.append(media)
            try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        }

        // A title in Marathi.
        _ = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "नमस्कार")), at: MediaTime(seconds: 0.5),
            size: Overlay.defaultTextSize, in: &project.timeline
        )

        // Only when asked for: a second title almost off the bottom edge,
        // for Edit Doctor to find.
        if arguments.contains("-uiTestEdgeTitle") {
            let edgeID = try TimelineEditor.addOverlay(
                .text(TextStyle(text: "Sale")), at: MediaTime(seconds: 3.5),
                size: Overlay.defaultTextSize, in: &project.timeline
            )
            if var overlay = project.timeline.overlays.first(where: { $0.id == edgeID }) {
                overlay.centerY = 0.97
                try TimelineEditor.updateOverlay(overlay, in: &project.timeline)
            }
        }

        // A small picture in the top-right corner.
        let pictureURL = scratch.appendingPathComponent("Badge.png")
        try badgePNG().write(to: pictureURL)
        let picture = try await MediaImporter.importImage(at: pictureURL, originalName: "Badge.png", into: mediaDirectory)
        project.media.append(picture)
        let pictureID = try TimelineEditor.addOverlay(
            .image(mediaID: picture.id), at: MediaTime(seconds: 1), size: 0.16, in: &project.timeline
        )
        if var overlay = project.timeline.overlays.first(where: { $0.id == pictureID }) {
            overlay.centerX = 0.85
            overlay.centerY = 0.22
            try TimelineEditor.updateOverlay(overlay, in: &project.timeline)
        }

        // Only when asked for, so the other tests keep the project they
        // know: the second video again, small, on top of the first.
        if arguments.contains("-uiTestVideoOnTop"),
           let second = project.media.first(where: { $0.originalName == "Orange clip" }) {
            _ = try TimelineEditor.addVideoOverlay(media: second, at: MediaTime(seconds: 0.5), in: &project.timeline)
        }

        // Four seconds of a quiet tone as the music.
        let toneURL = scratch.appendingPathComponent("Tone.wav")
        try toneWAV(seconds: 4).write(to: toneURL)
        let tone = try await MediaImporter.importAudio(at: toneURL, originalName: "Tone.wav", into: mediaDirectory)
        project.media.append(tone)
        _ = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)

        // Saved last, so the project appears on the home screen only when it
        // is complete.
        try store.save(project)
    }

    private struct SeedError: Error {
        let message: String
    }

    /// Coloured corners, a grid and a white box in the middle.
    private static func patternImage(width: Int, height: Int) throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.08, green: 0.20, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.30, green: 0.45, blue: 0.80, alpha: 1).setFill()
            for step in 1..<8 {
                context.fill(CGRect(x: size.width * CGFloat(step) / 8 - 1, y: 0, width: 2, height: size.height))
                context.fill(CGRect(x: 0, y: size.height * CGFloat(step) / 8 - 1, width: size.width, height: 2))
            }
            let corner = CGSize(width: size.width * 0.12, height: size.height * 0.12)
            let corners: [(UIColor, CGPoint)] = [
                (.systemRed, CGPoint(x: 0, y: 0)),
                (.systemGreen, CGPoint(x: size.width - corner.width, y: 0)),
                (.systemYellow, CGPoint(x: 0, y: size.height - corner.height)),
                (.systemPurple, CGPoint(x: size.width - corner.width, y: size.height - corner.height)),
            ]
            for (colour, origin) in corners {
                colour.setFill()
                context.fill(CGRect(origin: origin, size: corner))
            }
            UIColor.white.setFill()
            context.fill(CGRect(x: size.width * 0.4, y: size.height * 0.4, width: size.width * 0.2, height: size.height * 0.2))
        }
        guard let pattern = image.cgImage else { throw SeedError(message: "no pattern picture") }
        return pattern
    }

    private static func writeVideo(to url: URL, width: Int, height: Int, seconds: Double, colour: UIColor) async throws {
        let fps: Int32 = 30
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        guard writer.canAdd(input) else { throw SeedError(message: "cannot add the video input") }
        writer.add(input)
        guard writer.startWriting() else {
            throw SeedError(message: "startWriting failed: \(String(describing: writer.error))")
        }
        writer.startSession(atSourceTime: .zero)

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        colour.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let pixel: [UInt8] = [UInt8(blue * 255), UInt8(green * 255), UInt8(red * 255), 255]

        let frameCount = Int((seconds * Double(fps)).rounded())
        for frame in 0..<frameCount {
            // A simulator's encoder can take minutes to start the first time.
            let deadline = Date().addingTimeInterval(300)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 20_000_000)
                if writer.status == .failed {
                    throw SeedError(message: "writer failed: \(String(describing: writer.error))")
                }
                if Date() > deadline { throw SeedError(message: "writer never became ready") }
            }
            var created: CVPixelBuffer?
            let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
            CVPixelBufferCreate(
                kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
                attributes as CFDictionary, &created
            )
            guard let buffer = created else { throw SeedError(message: "no pixel buffer") }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                // One call fills the whole frame with the same four bytes.
                memset_pattern4(base, pixel, CVPixelBufferGetBytesPerRow(buffer) * height)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps)) else {
                throw SeedError(message: "append failed: \(String(describing: writer.error))")
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frameCount), timescale: fps))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw SeedError(message: "finishWriting failed: \(String(describing: writer.error))")
        }
    }

    private static func badgePNG() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: 240, height: 240)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
            UIColor(red: 0.98, green: 0.62, blue: 0.16, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 40, y: 40, width: 160, height: 160))
        }
        guard let data = image.pngData() else { throw SeedError(message: "no PNG data") }
        return data
    }

    /// A 16-bit mono WAV file holding a 440 Hz tone.
    private static func toneWAV(seconds: Double) -> Data {
        let rate = 44_100
        let count = Int(seconds * Double(rate))
        var data = Data()
        func append32(_ value: UInt32) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        func append16(_ value: UInt16) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(UInt32(36 + count * 2))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        append32(16)
        append16(1)
        append16(1)
        append32(UInt32(rate))
        append32(UInt32(rate * 2))
        append16(2)
        append16(16)
        data.append(contentsOf: Array("data".utf8))
        append32(UInt32(count * 2))
        for index in 0..<count {
            let value = sin(2 * Double.pi * 440 * Double(index) / Double(rate)) * 0.2
            append16(UInt16(bitPattern: Int16(value * 32_767)))
        }
        return data
    }
}
#endif
