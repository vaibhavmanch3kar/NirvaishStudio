import AVFoundation
import CoreGraphics
import XCTest
@testable import NirvaishStudio

/// Makes small solid-colour videos of a known size and length, so tests never
/// depend on real footage.
enum FixtureVideo {
    struct FixtureError: Error {
        let message: String
    }

    static func make(
        at url: URL,
        width: Int,
        height: Int,
        seconds: Double,
        fps: Int32 = 30,
        red: UInt8,
        green: UInt8,
        blue: UInt8,
        secondHalf: (red: UInt8, green: UInt8, blue: UInt8)? = nil
    ) async throws {
        try? FileManager.default.removeItem(at: url)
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
        guard writer.canAdd(input) else { throw FixtureError(message: "Cannot add video input") }
        writer.add(input)
        guard writer.startWriting() else {
            throw FixtureError(message: "startWriting failed: \(String(describing: writer.error))")
        }
        writer.startSession(atSourceTime: .zero)

        let frameCount = Int((seconds * Double(fps)).rounded())
        for frame in 0..<frameCount {
            // The simulator's encoder can take minutes to warm up the first
            // time it is used on a fresh build machine.
            let deadline = Date().addingTimeInterval(300)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 20_000_000)
                if writer.status == .failed {
                    throw FixtureError(message: "Writer failed: \(String(describing: writer.error))")
                }
                if Date() > deadline { throw FixtureError(message: "Writer never became ready") }
            }
            // With `secondHalf`, the colour changes half-way through.
            let colour = frame >= frameCount / 2 ? (secondHalf ?? (red, green, blue)) : (red, green, blue)
            let buffer = try makeBuffer(
                width: width, height: height, red: colour.0, green: colour.1, blue: colour.2
            )
            let time = CMTime(value: CMTimeValue(frame), timescale: fps)
            guard adaptor.append(buffer, withPresentationTime: time) else {
                throw FixtureError(message: "append failed: \(String(describing: writer.error))")
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frameCount), timescale: fps))
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw FixtureError(message: "finishWriting failed: \(String(describing: writer.error))")
        }
    }

    private static func makeBuffer(width: Int, height: Int, red: UInt8, green: UInt8, blue: UInt8) throws -> CVPixelBuffer {
        var created: CVPixelBuffer?
        let attributes: [String: Any] = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA,
            attributes as CFDictionary, &created
        )
        guard status == kCVReturnSuccess, let buffer = created else {
            throw FixtureError(message: "CVPixelBufferCreate failed (\(status))")
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else {
            throw FixtureError(message: "No pixel buffer base address")
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        for row in 0..<height {
            for column in 0..<width {
                let offset = row * bytesPerRow + column * 4
                pixels[offset] = blue
                pixels[offset + 1] = green
                pixels[offset + 2] = red
                pixels[offset + 3] = 255
            }
        }
        return buffer
    }
}

/// Keeps a copy of a file a test exported, when the build machine asks for
/// samples, so the finished videos can be looked at and measured by tools
/// outside the app.
enum SampleExports {
    static func keep(_ url: URL, as name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SAMPLE_EXPORTS"], !folder.isEmpty else { return }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent("\(name).\(url.pathExtension)")
        try? FileManager.default.removeItem(at: destination)
        try? FileManager.default.copyItem(at: url, to: destination)
    }
}

@MainActor
final class ProgressBox {
    var last = 0.0
}

final class FitTransformTests: XCTestCase {
    func testLandscapeSourceIsLetterboxedInPortraitFrame() {
        let transform = CompositionBuilder.fitTransform(
            naturalSize: CGSize(width: 1920, height: 1080),
            preferredTransform: .identity,
            renderSize: CGSize(width: 1080, height: 1920)
        )
        let placed = CGRect(x: 0, y: 0, width: 1920, height: 1080).applying(transform)
        XCTAssertEqual(placed.width, 1080, accuracy: 0.01)
        XCTAssertEqual(placed.height, 607.5, accuracy: 0.01)
        XCTAssertEqual(placed.midX, 540, accuracy: 0.01)
        XCTAssertEqual(placed.midY, 960, accuracy: 0.01)
    }

    func testRotatedPhoneVideoFillsPortraitFrame() {
        // A phone held upright records 1920x1080 pixels with a 90 degree turn.
        let rotation = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)
        let transform = CompositionBuilder.fitTransform(
            naturalSize: CGSize(width: 1920, height: 1080),
            preferredTransform: rotation,
            renderSize: CGSize(width: 1080, height: 1920)
        )
        let placed = CGRect(x: 0, y: 0, width: 1920, height: 1080).applying(transform)
        XCTAssertEqual(placed.minX, 0, accuracy: 0.01)
        XCTAssertEqual(placed.minY, 0, accuracy: 0.01)
        XCTAssertEqual(placed.width, 1080, accuracy: 0.01)
        XCTAssertEqual(placed.height, 1920, accuracy: 0.01)
    }
}

/// Imports generated videos, edits them, exports a real file and reads the
/// file back to check it. This is the test that proves the export engine,
/// and it has to run on a Mac or a macOS build machine.
@MainActor
final class ExportIntegrationTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("export-tests-\(UUID().uuidString)", isDirectory: true)
        store = ProjectStore(rootURL: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    private func importFixture(
        named name: String, width: Int, height: Int, seconds: Double,
        red: UInt8, green: UInt8, blue: UInt8, into project: Project
    ) async throws -> MediaItem {
        let source = root.appendingPathComponent(name)
        try await FixtureVideo.make(
            at: source, width: width, height: height, seconds: seconds,
            red: red, green: green, blue: blue
        )
        return try await MediaImporter.importVideo(
            at: source, originalName: name, into: store.mediaDirectory(for: project.id)
        )
    }

    func testImporterReadsFixtureProperties() async throws {
        let project = try store.create(name: "Import", canvas: .landscape16x9, frameRate: 30)
        let item = try await importFixture(
            named: "red.mov", width: 640, height: 360, seconds: 2,
            red: 255, green: 0, blue: 0, into: project
        )
        XCTAssertEqual(item.pixelWidth, 640)
        XCTAssertEqual(item.pixelHeight, 360)
        XCTAssertEqual(item.duration.seconds, 2, accuracy: 0.05)
        XCTAssertFalse(item.hasAudio)
        let copied = store.mediaDirectory(for: project.id).appendingPathComponent(item.fileName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copied.path))
    }

    func testImporterRejectsFileThatIsNotVideo() async throws {
        let project = try store.create(name: "Bad", canvas: .landscape16x9, frameRate: 30)
        let bogus = root.appendingPathComponent("bogus.mov")
        try Data("this is not a movie".utf8).write(to: bogus)
        do {
            _ = try await MediaImporter.importVideo(
                at: bogus, originalName: "bogus.mov", into: store.mediaDirectory(for: project.id)
            )
            XCTFail("A file that is not a video must not import")
        } catch {
            // Expected. The rejected copy must not be left behind.
            let leftovers = try FileManager.default.contentsOfDirectory(
                atPath: store.mediaDirectory(for: project.id).path
            )
            XCTAssertTrue(leftovers.isEmpty)
        }
    }

    func testEditedTimelineExportsWithExpectedSizeAndLength() async throws {
        var project = try store.create(name: "Export test", canvas: .landscape16x9, frameRate: 30)
        let red = try await importFixture(
            named: "red.mov", width: 640, height: 360, seconds: 2,
            red: 255, green: 0, blue: 0, into: project
        )
        let blue = try await importFixture(
            named: "blue.mov", width: 360, height: 640, seconds: 1,
            red: 0, green: 0, blue: 255, into: project
        )
        project.media = [red, blue]
        try TimelineEditor.append(TimelineEditor.makeClip(for: red), to: &project.timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: blue), to: &project.timeline)

        // Trim half a second off the start of the red clip, then split it.
        let redClipID = project.timeline.clips[0].id
        try TimelineEditor.trimLeading(clipID: redClipID, by: MediaTime(seconds: 0.5), in: &project.timeline)
        try TimelineEditor.split(at: MediaTime(seconds: 1), in: &project.timeline)
        XCTAssertEqual(project.timeline.clips.count, 3)
        XCTAssertEqual(project.timeline.duration.seconds, 2.5, accuracy: 0.001)

        var settings = ExportSettings()
        settings.resolution = .p720
        settings.frameRate = 30
        settings.codec = .h264
        settings.container = .mp4

        let progress = ProgressBox()
        let url = try await ExportService.export(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            settings: settings
        ) { value in
            progress.last = value
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(url.pathExtension, "mp4")
        XCTAssertEqual(progress.last, 1, accuracy: 0.001)

        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 1280)
        XCTAssertEqual(info.height, 720)
        XCTAssertEqual(info.durationSeconds, 2.5, accuracy: 0.15)
        XCTAssertEqual(info.frameRate, 30, accuracy: 1)
        XCTAssertFalse(info.hasAudio)
        XCTAssertGreaterThan(info.fileSizeBytes, 0)
    }

    func testPortraitCanvasExportsPortraitFile() async throws {
        var project = try store.create(name: "Portrait", canvas: .portrait9x16, frameRate: 30)
        let green = try await importFixture(
            named: "green.mov", width: 640, height: 360, seconds: 1,
            red: 0, green: 255, blue: 0, into: project
        )
        project.media = [green]
        try TimelineEditor.append(TimelineEditor.makeClip(for: green), to: &project.timeline)

        var settings = ExportSettings()
        settings.resolution = .p480
        let url = try await ExportService.export(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            settings: settings
        ) { _ in }
        SampleExports.keep(url, as: "10-portrait-480p")

        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 480)
        XCTAssertEqual(info.height, 854)
        XCTAssertEqual(info.durationSeconds, 1, accuracy: 0.15)
    }

    func testCinemaCanvasExportsAWideFile() async throws {
        var project = try store.create(name: "Cinema", canvas: .cinematic21x9, frameRate: 24)
        let green = try await importFixture(
            named: "green-wide.mov", width: 640, height: 360, seconds: 1,
            red: 0, green: 255, blue: 0, into: project
        )
        project.media = [green]
        try TimelineEditor.append(TimelineEditor.makeClip(for: green), to: &project.timeline)

        var settings = ExportSettings()
        settings.resolution = .p480
        let url = try await ExportService.export(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            settings: settings
        ) { _ in }
        SampleExports.keep(url, as: "11-cinema-21x9-480p")

        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 1120)
        XCTAssertEqual(info.height, 480)
        XCTAssertEqual(info.durationSeconds, 1, accuracy: 0.15)
    }

    func testEmptyTimelineDoesNotExport() async throws {
        let project = try store.create(name: "Empty", canvas: .landscape16x9, frameRate: 30)
        do {
            _ = try await ExportService.export(
                project: project,
                mediaDirectory: store.mediaDirectory(for: project.id),
                settings: ExportSettings()
            ) { _ in }
            XCTFail("An empty timeline must not export")
        } catch {
            // Expected.
        }
    }
}
