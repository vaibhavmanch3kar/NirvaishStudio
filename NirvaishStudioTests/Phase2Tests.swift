import AVFoundation
import CoreGraphics
import UIKit
import XCTest
@testable import NirvaishStudio

// MARK: Editing rules for titles, photos and audio

final class OverlayAndAudioEditingTests: XCTestCase {
    private let video = MediaItem(
        id: UUID(), fileName: "v.mov", originalName: "V",
        duration: MediaTime(seconds: 10), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
    )
    private let shortVideo = MediaItem(
        id: UUID(), fileName: "s.mov", originalName: "S",
        duration: MediaTime(seconds: 4), pixelWidth: 1920, pixelHeight: 1080, hasAudio: false
    )
    private let song = MediaItem(
        id: UUID(), fileName: "song.m4a", originalName: "Song",
        duration: MediaTime(seconds: 5), pixelWidth: 0, pixelHeight: 0, hasAudio: true, kind: .audio
    )
    private let photo = MediaItem(
        id: UUID(), fileName: "p.png", originalName: "P",
        duration: .zero, pixelWidth: 200, pixelHeight: 100, hasAudio: false, kind: .image
    )

    /// 14 seconds: a 10 second clip then a 4 second clip.
    private func makeTimeline() throws -> Timeline {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: video), to: &timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: shortVideo), to: &timeline)
        return timeline
    }

    private func text(_ string: String = "Hello") -> OverlayContent {
        .text(TextStyle(text: string))
    }

    func testOverlayNeedsAVideoFirst() {
        var timeline = Timeline()
        XCTAssertThrowsError(try TimelineEditor.addOverlay(text(), at: .zero, size: 0.07, in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .emptyTimeline)
        }
        XCTAssertThrowsError(try TimelineEditor.addAudio(media: song, at: .zero, in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .emptyTimeline)
        }
    }

    func testOverlayIsThreeSecondsOrUpToTheEnd() throws {
        var timeline = try makeTimeline()
        let first = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 1), size: 0.07, in: &timeline)
        let late = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 12), size: 0.07, in: &timeline)
        let a = try XCTUnwrap(timeline.overlays.first { $0.id == first })
        let b = try XCTUnwrap(timeline.overlays.first { $0.id == late })
        XCTAssertEqual(a.duration.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(b.start.seconds, 12, accuracy: 0.001)
        XCTAssertEqual(b.duration.seconds, 2, accuracy: 0.001)
        // Overlays never make the project longer.
        XCTAssertEqual(timeline.duration.seconds, 14, accuracy: 0.001)
    }

    func testOverlappingOverlaysGetSeparateRows() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.addOverlay(text("one"), at: MediaTime(seconds: 1), size: 0.07, in: &timeline)
        try TimelineEditor.addOverlay(text("two"), at: MediaTime(seconds: 2), size: 0.07, in: &timeline)
        try TimelineEditor.addOverlay(text("three"), at: MediaTime(seconds: 8), size: 0.07, in: &timeline)
        XCTAssertEqual(timeline.overlays.map(\.lane), [0, 1, 0])
        XCTAssertEqual(timeline.overlayLaneCount, 2)
    }

    func testMoveOverlayStaysInsideTheVideo() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 1), size: 0.07, in: &timeline)
        try TimelineEditor.moveOverlay(id: id, toStart: MediaTime(seconds: 100), in: &timeline)
        XCTAssertEqual(timeline.overlays[0].start.seconds, 11, accuracy: 0.001)
        try TimelineEditor.moveOverlay(id: id, toStart: MediaTime(ticks: -5_000), in: &timeline)
        XCTAssertEqual(timeline.overlays[0].start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(timeline.overlays[0].duration.seconds, 3, accuracy: 0.001)
    }

    func testTrimOverlayEdges() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 4), size: 0.07, in: &timeline)

        try TimelineEditor.trimOverlay(id: id, edge: .leading, by: MediaTime(seconds: 1), in: &timeline)
        XCTAssertEqual(timeline.overlays[0].start.seconds, 5, accuracy: 0.001)
        XCTAssertEqual(timeline.overlays[0].end.seconds, 7, accuracy: 0.001)

        // Dragging the start far past the end leaves the shortest allowed item.
        try TimelineEditor.trimOverlay(id: id, edge: .leading, by: MediaTime(seconds: 50), in: &timeline)
        XCTAssertEqual(timeline.overlays[0].duration, TimelineEditor.minimumClipDuration)
        XCTAssertEqual(timeline.overlays[0].end.seconds, 7, accuracy: 0.001)

        // Dragging the end far to the right stops at the end of the video.
        try TimelineEditor.trimOverlay(id: id, edge: .trailing, by: MediaTime(seconds: 50), in: &timeline)
        XCTAssertEqual(timeline.overlays[0].end.seconds, 14, accuracy: 0.001)
    }

    func testUpdateOverlayClampsLookAndKeepsTiming() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 4), size: 0.07, in: &timeline)
        var changed = try XCTUnwrap(timeline.overlays.first { $0.id == id })
        changed.centerX = 3
        changed.centerY = -1
        changed.size = 50
        changed.opacity = 7
        changed.start = MediaTime(seconds: 9)
        try TimelineEditor.updateOverlay(changed, in: &timeline)
        let result = timeline.overlays[0]
        XCTAssertEqual(result.centerX, 1)
        XCTAssertEqual(result.centerY, 0)
        XCTAssertEqual(result.size, Overlay.textSizeRange.upperBound)
        XCTAssertEqual(result.opacity, 1)
        XCTAssertEqual(result.start.seconds, 4, accuracy: 0.001)
    }

    func testAudioTrimRespectsTheSourceFile() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addAudio(media: song, at: MediaTime(seconds: 2), in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].duration.seconds, 5, accuracy: 0.001)

        // There is no sound before the start of the file to reveal.
        try TimelineEditor.trimAudio(id: id, edge: .leading, by: MediaTime(ticks: -60_000), mediaDuration: song.duration, in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].start.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(timeline.audioClips[0].sourceStart.seconds, 0, accuracy: 0.001)

        try TimelineEditor.trimAudio(id: id, edge: .leading, by: MediaTime(seconds: 1), mediaDuration: song.duration, in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].start.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(timeline.audioClips[0].sourceStart.seconds, 1, accuracy: 0.001)
        XCTAssertEqual(timeline.audioClips[0].duration.seconds, 4, accuracy: 0.001)

        // The end cannot run past the end of the file.
        try TimelineEditor.trimAudio(id: id, edge: .trailing, by: MediaTime(seconds: 10), mediaDuration: song.duration, in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].duration.seconds, 4, accuracy: 0.001)
    }

    func testAudioNearTheEndIsCutToTheVideoLength() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.addAudio(media: song, at: MediaTime(seconds: 12), in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].duration.seconds, 2, accuracy: 0.001)
    }

    func testFadesNeverOverlap() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addAudio(media: song, at: .zero, in: &timeline)
        try TimelineEditor.setAudioFades(id: id, fadeIn: MediaTime(seconds: 9), fadeOut: MediaTime(seconds: 1), in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].fadeIn.seconds, 2.5, accuracy: 0.001)
        XCTAssertEqual(timeline.audioClips[0].fadeOut.seconds, 1, accuracy: 0.001)
        try TimelineEditor.setAudioVolume(id: id, volume: 9, in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].volume, 2)
    }

    func testShorteningTheVideoTrimsWhatSitsOnIt() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.addOverlay(text("late"), at: MediaTime(seconds: 11), size: 0.07, in: &timeline)
        try TimelineEditor.addOverlay(text("straddles"), at: MediaTime(seconds: 8), size: 0.07, in: &timeline)
        try TimelineEditor.addAudio(media: song, at: MediaTime(seconds: 7), in: &timeline)

        // Removing the second clip leaves 10 seconds.
        try TimelineEditor.remove(clipID: timeline.clips[1].id, from: &timeline)
        TimelineEditor.fitAttachments(&timeline)

        XCTAssertEqual(timeline.overlays.count, 1)
        XCTAssertEqual(timeline.overlays[0].end.seconds, 10, accuracy: 0.001)
        XCTAssertEqual(timeline.audioClips.count, 1)
        XCTAssertEqual(timeline.audioClips[0].duration.seconds, 3, accuracy: 0.001)
    }

    func testDuplicateOverlayGoesOnAFreeRow() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addOverlay(text(), at: MediaTime(seconds: 1), size: 0.07, in: &timeline)
        let copy = try TimelineEditor.duplicateOverlay(id: id, in: &timeline)
        XCTAssertNotEqual(copy, id)
        XCTAssertEqual(timeline.overlays.map(\.lane), [0, 1])
        try TimelineEditor.removeOverlay(id: id, from: &timeline)
        XCTAssertEqual(timeline.overlays.map(\.id), [copy])
    }

    func testSanitizeDropsPicturesAndAudioWithoutFiles() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.addOverlay(text(), at: .zero, size: 0.07, in: &timeline)
        try TimelineEditor.addOverlay(.image(mediaID: photo.id), at: .zero, size: 0.4, in: &timeline)
        try TimelineEditor.addAudio(media: song, at: .zero, in: &timeline)

        // The photo and the song are not in the media list.
        let dropped = TimelineEditor.sanitize(&timeline, media: [video, shortVideo])
        XCTAssertEqual(dropped, 2)
        XCTAssertEqual(timeline.overlays.count, 1)
        XCTAssertTrue(timeline.overlays[0].isText)
        XCTAssertTrue(timeline.audioClips.isEmpty)
    }

    func testTimelineWithOverlaysSurvivesSavingAndLoading() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.addOverlay(text("नमस्ते"), at: .zero, size: 0.07, in: &timeline)
        try TimelineEditor.addOverlay(.image(mediaID: photo.id), at: .zero, size: 0.4, in: &timeline)
        try TimelineEditor.addAudio(media: song, at: .zero, in: &timeline)
        let data = try JSONEncoder().encode(timeline)
        XCTAssertEqual(try JSONDecoder().decode(Timeline.self, from: data), timeline)
    }
}

// MARK: Opening projects saved by the first version

@MainActor
final class ProjectFormatUpgradeTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("upgrade-tests-\(UUID().uuidString)", isDirectory: true)
        store = ProjectStore(rootURL: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testFormatOneProjectOpensWithItsClips() throws {
        var project = try store.create(name: "Old", canvas: .landscape16x9, frameRate: 30)
        let media = MediaItem(
            id: UUID(), fileName: "a.mov", originalName: "A",
            duration: MediaTime(seconds: 6), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
        )
        project.media = [media]
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        try store.save(project)

        // Rewrite the file the way format 1 wrote it: no overlays, no audio
        // clips, no media kind.
        let file = store.directory(for: project.id).appendingPathComponent("project.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["formatVersion"] = 1
        var timeline = try XCTUnwrap(json["timeline"] as? [String: Any])
        XCTAssertNotNil(timeline.removeValue(forKey: "overlays"))
        XCTAssertNotNil(timeline.removeValue(forKey: "audioClips"))
        json["timeline"] = timeline
        var mediaList = try XCTUnwrap(json["media"] as? [[String: Any]])
        XCTAssertNotNil(mediaList[0].removeValue(forKey: "kind"))
        json["media"] = mediaList
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        let loaded = try store.load(id: project.id)
        XCTAssertEqual(loaded.formatVersion, Project.currentFormatVersion)
        XCTAssertEqual(loaded.timeline.clips.count, 1)
        XCTAssertEqual(loaded.timeline.clips[0].duration.seconds, 6, accuracy: 0.001)
        XCTAssertTrue(loaded.timeline.overlays.isEmpty)
        XCTAssertTrue(loaded.timeline.audioClips.isEmpty)
        XCTAssertEqual(loaded.media[0].kind, .video)
    }
}

// MARK: Placing things on the frame

final class FramePlacementTests: XCTestCase {
    func testSameSizeSourceIsNotMovedOrFlipped() {
        let size = CGSize(width: 640, height: 360)
        let fit = CompositionBuilder.fitTransform(naturalSize: size, preferredTransform: .identity, renderSize: size)
        let transform = FrameCompositor.coreImageTransform(fit, sourceHeight: 360, renderHeight: 360)
        let topLeft = CGPoint(x: 0, y: 360).applying(transform)
        let bottomRight = CGPoint(x: 640, y: 0).applying(transform)
        XCTAssertEqual(topLeft.x, 0, accuracy: 0.01)
        XCTAssertEqual(topLeft.y, 360, accuracy: 0.01)
        XCTAssertEqual(bottomRight.x, 640, accuracy: 0.01)
        XCTAssertEqual(bottomRight.y, 0, accuracy: 0.01)
    }

    func testLandscapeSourceIsCentredInPortraitFrame() {
        let fit = CompositionBuilder.fitTransform(
            naturalSize: CGSize(width: 640, height: 360),
            preferredTransform: .identity,
            renderSize: CGSize(width: 360, height: 640)
        )
        let transform = FrameCompositor.coreImageTransform(fit, sourceHeight: 360, renderHeight: 640)
        let placed = CGRect(x: 0, y: 0, width: 640, height: 360).applying(transform)
        XCTAssertEqual(placed.width, 360, accuracy: 0.01)
        XCTAssertEqual(placed.height, 202.5, accuracy: 0.01)
        XCTAssertEqual(placed.midX, 180, accuracy: 0.01)
        XCTAssertEqual(placed.midY, 320, accuracy: 0.01)
    }

    func testUprightPhoneVideoKeepsItsTopAtTheTop() {
        // A phone held upright stores 1920x1080 pixels with a quarter turn:
        // the first stored pixel belongs at the top-right of the picture.
        let rotation = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 1080, ty: 0)
        let fit = CompositionBuilder.fitTransform(
            naturalSize: CGSize(width: 1920, height: 1080),
            preferredTransform: rotation,
            renderSize: CGSize(width: 1080, height: 1920)
        )
        let transform = FrameCompositor.coreImageTransform(fit, sourceHeight: 1080, renderHeight: 1920)
        // In Core Image the first stored pixel is at the top-left of the
        // buffer, (0, height); top-right of the frame is (width, height).
        let firstPixel = CGPoint(x: 0, y: 1080).applying(transform)
        XCTAssertEqual(firstPixel.x, 1080, accuracy: 0.01)
        XCTAssertEqual(firstPixel.y, 1920, accuracy: 0.01)
        let placed = CGRect(x: 0, y: 0, width: 1920, height: 1080).applying(transform)
        XCTAssertEqual(placed.width, 1080, accuracy: 0.01)
        XCTAssertEqual(placed.height, 1920, accuracy: 0.01)
    }
}

// MARK: Drawing text

final class OverlayRendererTests: XCTestCase {
    private func inkedPixels(in image: CGImage) -> Int {
        let width = image.width
        let height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { pointer in
            guard let context = CGContext(
                data: pointer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var count = 0
        for index in stride(from: 3, to: data.count, by: 4) where data[index] > 128 {
            count += 1
        }
        return count
    }

    func testMarathiTextIsDrawn() throws {
        let style = TextStyle(text: "नमस्ते, मराठी क्षत्रिय", hasShadow: false)
        let image = try XCTUnwrap(OverlayRenderer.textImage(style, fontSize: 60, maxWidth: 1000))
        XCTAssertGreaterThan(inkedPixels(in: image), 500)
        let size = OverlayRenderer.textPixelSize(style, fontSize: 60, maxWidth: 1000)
        XCTAssertEqual(CGFloat(image.width), size.width, accuracy: 1)
        XCTAssertEqual(CGFloat(image.height), size.height, accuracy: 1)
    }

    func testEachLetteringSettingChangesWhatIsDrawn() throws {
        let plain = TextStyle(text: "Nirvaish नमस्ते\nStudio", hasShadow: false)
        let plainImage = try XCTUnwrap(OverlayRenderer.textImage(plain, fontSize: 60, maxWidth: 1000))
        let plainSize = OverlayRenderer.textPixelSize(plain, fontSize: 60, maxWidth: 1000)

        var changes: [(String, TextStyle)] = []
        for face in TextFace.allCases where face != .standard {
            var style = plain; style.face = face; changes.append((face.title, style))
        }
        var slanted = plain; slanted.isItalic = true; changes.append(("slanted", slanted))
        var left = plain; left.alignment = .leading; changes.append(("left", left))
        var right = plain; right.alignment = .trailing; changes.append(("right", right))
        var outlined = plain; outlined.outline = 1; changes.append(("outline", outlined))
        for (name, style) in changes {
            let image = try XCTUnwrap(OverlayRenderer.textImage(style, fontSize: 60, maxWidth: 1000), name)
            XCTAssertGreaterThan(inkedPixels(in: image), 500, name)
            XCTAssertNotEqual(image.dataProvider?.data as Data?, plainImage.dataProvider?.data as Data?, "\(name) drew the same picture as plain text")
        }

        var wide = plain; wide.letterSpacing = 0.3
        XCTAssertGreaterThan(OverlayRenderer.textPixelSize(wide, fontSize: 60, maxWidth: 2000).width, plainSize.width + 60)
        var tall = plain; tall.lineSpacing = 0.5
        XCTAssertGreaterThan(OverlayRenderer.textPixelSize(tall, fontSize: 60, maxWidth: 1000).height, plainSize.height + 20)
    }

    func testATitleSavedBeforeLetteringSettingsStillOpens() throws {
        let old = Data(#"{"text":"जुने","color":{"red":1,"green":1,"blue":1,"alpha":1},"isBold":true,"hasBackground":false,"hasShadow":true}"#.utf8)
        let style = try JSONDecoder().decode(TextStyle.self, from: old)
        XCTAssertEqual(style, TextStyle(text: "जुने"))

        var fancy = TextStyle(text: "x")
        fancy.face = .serif; fancy.isItalic = true; fancy.alignment = .trailing
        fancy.outline = 0.5; fancy.letterSpacing = 0.1; fancy.lineSpacing = 0.2
        let again = try JSONDecoder().decode(TextStyle.self, from: JSONEncoder().encode(fancy))
        XCTAssertEqual(again, fancy)

        // Values from a newer or damaged file are brought into range.
        let odd = Data(#"{"text":"x","face":"comic","alignment":"justified","outline":9,"letterSpacing":-3}"#.utf8)
        let cleaned = try JSONDecoder().decode(TextStyle.self, from: odd)
        XCTAssertEqual(cleaned.face, .standard)
        XCTAssertEqual(cleaned.alignment, .center)
        XCTAssertEqual(cleaned.outline, 1)
        XCTAssertEqual(cleaned.letterSpacing, TextStyle.letterSpacingRange.lowerBound)
    }

    func testConjunctIsShapedNotSpelledOut() {
        // "क्ष" is three characters that join into one letter. If shaping were
        // skipped it would be as wide as the letters drawn apart.
        let joined = OverlayRenderer.textPixelSize(TextStyle(text: "क्ष"), fontSize: 100, maxWidth: 2000)
        let apart = OverlayRenderer.textPixelSize(TextStyle(text: "क ् ष"), fontSize: 100, maxWidth: 2000)
        XCTAssertLessThan(joined.width, apart.width)
    }

    func testLongTextWrapsInsteadOfRunningOffTheFrame() {
        let style = TextStyle(text: "हा एक मोठा मजकूर आहे जो एका ओळीत बसणार नाही आणि म्हणून तो पुढच्या ओळीवर गेला पाहिजे")
        let oneLine = OverlayRenderer.textPixelSize(TextStyle(text: "हा"), fontSize: 60, maxWidth: 600)
        let wrapped = OverlayRenderer.textPixelSize(style, fontSize: 60, maxWidth: 600)
        XCTAssertLessThanOrEqual(wrapped.width, 600 + 2 * 18 + 1)
        XCTAssertGreaterThan(wrapped.height, oneLine.height * 1.8)
    }

    func testOverlayIsPlacedFromTheTopLeft() throws {
        let project = Project(name: "P", canvas: .landscape16x9, frameRate: 30)
        var overlay = Overlay(content: .text(TextStyle(text: "Top left")), start: .zero, duration: MediaTime(seconds: 1), size: 0.08)
        overlay.centerX = 0.25
        overlay.centerY = 0.25
        let image = try XCTUnwrap(OverlayRenderer.positionedImage(
            for: overlay, project: project,
            mediaDirectory: FileManager.default.temporaryDirectory,
            renderSize: CGSize(width: 1280, height: 720)
        ))
        // Core Image measures from the bottom, so a quarter down from the top
        // is three quarters up.
        XCTAssertEqual(image.extent.midX, 320, accuracy: 1)
        XCTAssertEqual(image.extent.midY, 540, accuracy: 1)
    }
}

// MARK: Exported files with overlays and audio

/// Reads real exported files back: the colour of chosen pixels and the
/// loudness of the sound. Runs only on a Mac or a macOS build machine.
@MainActor
final class OverlayExportTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("overlay-export-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    // MARK: Helpers

    private struct Frame {
        let width: Int
        let height: Int
        let data: [UInt8]

        func pixel(_ x: Int, _ y: Int) -> (red: Int, green: Int, blue: Int) {
            let offset = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
            return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
        }

        func isWhite(_ x: Int, _ y: Int) -> Bool {
            let p = pixel(x, y)
            return p.red > 200 && p.green > 200 && p.blue > 200
        }

        func isBlue(_ x: Int, _ y: Int) -> Bool {
            let p = pixel(x, y)
            return p.blue > p.red + 80 && p.blue > p.green + 80
        }
    }

    /// One frame of a video file, with row 0 at the top.
    private func frame(of url: URL, atSeconds seconds: Double) async throws -> Frame {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.appliesPreferredTrackTransform = true
        let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        let width = image.width
        let height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { pointer in
            guard let context = CGContext(
                data: pointer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return Frame(width: width, height: height, data: data)
    }

    /// A three-second (by default) steady tone as a WAV file.
    private func makeTone(named name: String, seconds: Double = 3) throws -> URL {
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
            let value = sin(2 * Double.pi * 440 * Double(index) / Double(rate)) * 0.5
            append16(UInt16(bitPattern: Int16(value * 32_767)))
        }
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func makeWhitePNG(named name: String, width: Int, height: Int) throws -> URL {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let url = root.appendingPathComponent(name)
        try XCTUnwrap(image.pngData()).write(to: url)
        return url
    }

    /// Loudness (root mean square of 16-bit samples) of a stretch of the
    /// first audio track.
    private func loudness(of url: URL, from start: Double, to end: Double) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        let track = try XCTUnwrap(tracks.first)
        // Samples come back at the file's own rate, channels interleaved.
        let descriptions = try await track.load(.formatDescriptions)
        let basic = try XCTUnwrap(descriptions.first?.audioStreamBasicDescription)
        let perSecond = basic.mSampleRate * Double(max(basic.mChannelsPerFrame, 1))
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var samples: [Int16] = []
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0 else { continue }
            var bytes = [UInt8](repeating: 0, count: length)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &bytes)
            bytes.withUnsafeBytes { raw in
                samples.append(contentsOf: raw.bindMemory(to: Int16.self))
            }
        }
        let first = min(Int(start * perSecond), samples.count)
        let last = min(Int(end * perSecond), samples.count)
        guard last > first else { return 0 }
        let sum = samples[first..<last].reduce(0.0) { $0 + Double($1) * Double($1) }
        return (sum / Double(last - first)).squareRoot()
    }

    /// A project holding one two-second blue 640x360 video.
    private func makeBlueProject(named name: String) async throws -> Project {
        var project = try store.create(name: name, canvas: .landscape16x9, frameRate: 30)
        let source = root.appendingPathComponent("blue-\(UUID().uuidString).mov")
        try await FixtureVideo.make(at: source, width: 640, height: 360, seconds: 2, red: 0, green: 0, blue: 255)
        let media = try await MediaImporter.importVideo(
            at: source, originalName: "blue.mov", into: store.mediaDirectory(for: project.id)
        )
        project.media = [media]
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        return project
    }

    private func export(_ project: Project) async throws -> URL {
        var settings = ExportSettings()
        settings.resolution = .p720
        settings.frameRate = 30
        settings.codec = .h264
        settings.container = .mp4
        return try await ExportService.export(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            settings: settings
        ) { _ in }
    }

    // MARK: Import

    func testImportsPictureAndAudioAndRejectsWrongFiles() async throws {
        let project = try store.create(name: "Import", canvas: .landscape16x9, frameRate: 30)
        let directory = store.mediaDirectory(for: project.id)

        let picture = try await MediaImporter.importImage(
            at: try makeWhitePNG(named: "white.png", width: 200, height: 100),
            originalName: "white.png", into: directory
        )
        XCTAssertEqual(picture.kind, .image)
        XCTAssertEqual(picture.pixelWidth, 200)
        XCTAssertEqual(picture.pixelHeight, 100)

        let tone = try await MediaImporter.importAudio(
            at: try makeTone(named: "tone.wav"), originalName: "tone.wav", into: directory
        )
        XCTAssertEqual(tone.kind, .audio)
        XCTAssertEqual(tone.duration.seconds, 3, accuracy: 0.05)

        let before = try FileManager.default.contentsOfDirectory(atPath: directory.path).count
        XCTAssertEqual(before, 2)

        let notAPicture = root.appendingPathComponent("fake.png")
        try Data("not a picture".utf8).write(to: notAPicture)
        do {
            _ = try await MediaImporter.importImage(at: notAPicture, originalName: "fake.png", into: directory)
            XCTFail("A file that is not a picture must not import")
        } catch {}

        // A video with no sound cannot be used as audio.
        let silent = root.appendingPathComponent("silent.mov")
        try await FixtureVideo.make(at: silent, width: 320, height: 180, seconds: 1, red: 9, green: 9, blue: 9)
        do {
            _ = try await MediaImporter.importAudio(at: silent, originalName: "silent.mov", into: directory)
            XCTFail("A silent video must not import as audio")
        } catch {}

        // Rejected files leave no copies behind.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, before)
    }

    // MARK: Pictures

    func testPictureAppearsWhereAndWhenItWasPlaced() async throws {
        var project = try await makeBlueProject(named: "Picture")
        let picture = try await MediaImporter.importImage(
            at: try makeWhitePNG(named: "white.png", width: 200, height: 100),
            originalName: "white.png", into: store.mediaDirectory(for: project.id)
        )
        project.media.append(picture)

        // From 0.5 s to 1.5 s, in the top-left quarter, one fifth of the
        // frame wide: 256x128 pixels centred on (320, 180) at 1280x720.
        let id = try TimelineEditor.addOverlay(
            .image(mediaID: picture.id), at: MediaTime(seconds: 0.5), size: 0.2, in: &project.timeline
        )
        try TimelineEditor.trimOverlay(id: id, edge: .trailing, by: MediaTime(ticks: -30_000), in: &project.timeline)
        var overlay = try XCTUnwrap(project.timeline.overlays.first)
        XCTAssertEqual(overlay.end.seconds, 1.5, accuracy: 0.001)
        overlay.centerX = 0.25
        overlay.centerY = 0.25
        try TimelineEditor.updateOverlay(overlay, in: &project.timeline)

        let url = try await export(project)
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 1280)
        XCTAssertEqual(info.height, 720)
        XCTAssertEqual(info.durationSeconds, 2, accuracy: 0.15)

        let during = try await frame(of: url, atSeconds: 1.0)
        XCTAssertEqual(during.width, 1280)
        XCTAssertTrue(during.isWhite(320, 180), "picture centre should be white, got \(during.pixel(320, 180))")
        XCTAssertTrue(during.isWhite(230, 140), "inside the picture should be white, got \(during.pixel(230, 140))")
        XCTAssertTrue(during.isBlue(320, 540), "below the picture should be video, got \(during.pixel(320, 540))")
        XCTAssertTrue(during.isBlue(960, 180), "right of the picture should be video, got \(during.pixel(960, 180))")
        XCTAssertTrue(during.isBlue(320, 300), "just under the picture should be video, got \(during.pixel(320, 300))")

        let before = try await frame(of: url, atSeconds: 0.2)
        XCTAssertTrue(before.isBlue(320, 180), "picture must not show before its start, got \(before.pixel(320, 180))")
        let after = try await frame(of: url, atSeconds: 1.8)
        XCTAssertTrue(after.isBlue(320, 180), "picture must not show after its end, got \(after.pixel(320, 180))")
    }

    // MARK: Text

    func testMarathiTitleIsBurnedIntoTheExport() async throws {
        var project = try await makeBlueProject(named: "Title")
        var style = TextStyle(text: "नमस्ते मराठी")
        style.hasShadow = false
        try TimelineEditor.addOverlay(.text(style), at: .zero, size: 0.15, in: &project.timeline)

        let url = try await export(project)
        SampleExports.keep(url, as: "01-marathi-title-720p")
        let shot = try await frame(of: url, atSeconds: 1.0)

        // White letters in the middle band of the frame, video elsewhere.
        var white = 0
        for y in stride(from: 280, to: 440, by: 2) {
            for x in stride(from: 240, to: 1040, by: 2) where shot.isWhite(x, y) {
                white += 1
            }
        }
        XCTAssertGreaterThan(white, 300, "expected white lettering near the centre")
        XCTAssertTrue(shot.isBlue(30, 30))
        XCTAssertTrue(shot.isBlue(1250, 690))
        XCTAssertTrue(shot.isBlue(640, 60))
    }

    func testAnOutlinedTitleKeepsItsOutlineInTheExport() async throws {
        func darkPixels(outline: Double) async throws -> Int {
            var project = try await makeBlueProject(named: "Outline \(outline)")
            var style = TextStyle(text: "NIRVAISH")
            style.hasShadow = false
            style.outline = outline
            try TimelineEditor.addOverlay(.text(style), at: .zero, size: 0.2, in: &project.timeline)
            let url = try await export(project)
            if outline > 0 { SampleExports.keep(url, as: "12-outlined-title-720p") }
            let shot = try await frame(of: url, atSeconds: 1.0)
            var dark = 0
            for y in stride(from: 260, to: 460, by: 2) {
                for x in stride(from: 200, to: 1080, by: 2) {
                    let pixel = shot.pixel(x, y)
                    if pixel.red < 70 && pixel.green < 70 && pixel.blue < 70 { dark += 1 }
                }
            }
            return dark
        }
        let without = try await darkPixels(outline: 0)
        let with = try await darkPixels(outline: 1)
        XCTAssertLessThan(without, 20, "white letters on blue should have nothing dark")
        XCTAssertGreaterThan(with, 150, "the outline should be drawn in the exported video")
    }

    // MARK: Audio

    func testAddedAudioIsMixedInAndFadesIn() async throws {
        var project = try await makeBlueProject(named: "Music")
        let tone = try await MediaImporter.importAudio(
            at: try makeTone(named: "tone.wav"), originalName: "tone.wav",
            into: store.mediaDirectory(for: project.id)
        )
        project.media.append(tone)
        let id = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)
        // Three seconds of sound on two seconds of video.
        XCTAssertEqual(project.timeline.audioClips[0].duration.seconds, 2, accuracy: 0.001)
        try TimelineEditor.setAudioFades(id: id, fadeIn: MediaTime(seconds: 1), fadeOut: .zero, in: &project.timeline)

        let url = try await export(project)
        let info = try await ExportService.inspect(url)
        XCTAssertTrue(info.hasAudio)
        XCTAssertEqual(info.durationSeconds, 2, accuracy: 0.2)

        let early = try await loudness(of: url, from: 0.05, to: 0.25)
        let full = try await loudness(of: url, from: 1.3, to: 1.8)
        XCTAssertGreaterThan(full, 3_000, "the tone should be clearly audible at full level")
        XCTAssertLessThan(early, full * 0.5, "the start should be quieter while fading in")
    }

    func testMutedAudioIsLeftOut() async throws {
        var project = try await makeBlueProject(named: "Muted")
        let tone = try await MediaImporter.importAudio(
            at: try makeTone(named: "tone.wav"), originalName: "tone.wav",
            into: store.mediaDirectory(for: project.id)
        )
        project.media.append(tone)
        let id = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)
        try TimelineEditor.setAudioMuted(id: id, muted: true, in: &project.timeline)

        let url = try await export(project)
        let info = try await ExportService.inspect(url)
        XCTAssertFalse(info.hasAudio)
    }

    // MARK: Rows

    func testAHiddenRowIsLeftOutOfTheExport() async throws {
        var project = try await makeBlueProject(named: "Hidden row")
        let picture = try await MediaImporter.importImage(
            at: try makeWhitePNG(named: "white.png", width: 200, height: 100),
            originalName: "white.png", into: store.mediaDirectory(for: project.id)
        )
        project.media.append(picture)
        let id = try TimelineEditor.addOverlay(
            .image(mediaID: picture.id), at: .zero, size: 0.2, in: &project.timeline
        )
        var overlay = try XCTUnwrap(project.timeline.overlays.first { $0.id == id })
        overlay.centerX = 0.25
        overlay.centerY = 0.25
        try TimelineEditor.updateOverlay(overlay, in: &project.timeline)

        let shown = try await frame(of: try await export(project), atSeconds: 1.0)
        XCTAssertTrue(shown.isWhite(320, 180), "the picture should show first, got \(shown.pixel(320, 180))")

        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(overlay.lane), in: &project.timeline)
        let hidden = try await frame(of: try await export(project), atSeconds: 1.0)
        XCTAssertTrue(hidden.isBlue(320, 180), "a hidden row must not be drawn, got \(hidden.pixel(320, 180))")
        XCTAssertEqual(project.timeline.overlays.count, 1, "hiding keeps the item in the project")
    }

    func testAMutedSoundRowIsLeftOutOfTheExport() async throws {
        var project = try await makeBlueProject(named: "Muted row")
        let tone = try await MediaImporter.importAudio(
            at: try makeTone(named: "tone.wav"), originalName: "tone.wav",
            into: store.mediaDirectory(for: project.id)
        )
        project.media.append(tone)
        let id = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)
        let lane = try XCTUnwrap(project.timeline.audioClips.first { $0.id == id }).lane

        let heard = try await ExportService.inspect(try await export(project))
        XCTAssertTrue(heard.hasAudio, "the tone should be in the export first")

        TimelineEditor.setRowState(RowState(isMuted: true), of: .audio(lane), in: &project.timeline)
        let silent = try await ExportService.inspect(try await export(project))
        XCTAssertFalse(silent.hasAudio, "a muted row must not be heard")
        XCTAssertFalse(project.timeline.audioClips[0].isMuted, "the clip's own switch is untouched")
    }
}
