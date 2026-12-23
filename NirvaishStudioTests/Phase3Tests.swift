import AVFoundation
import CoreImage
import XCTest
@testable import NirvaishStudio

// MARK: Speed and transitions: the editing rules

final class SpeedAndTransitionRuleTests: XCTestCase {
    private let long = MediaItem(
        id: UUID(), fileName: "a.mov", originalName: "A",
        duration: MediaTime(seconds: 10), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
    )
    private let short = MediaItem(
        id: UUID(), fileName: "b.mov", originalName: "B",
        duration: MediaTime(seconds: 4), pixelWidth: 1920, pixelHeight: 1080, hasAudio: false
    )

    /// A ten-second clip followed by a four-second clip.
    private func makeTimeline() throws -> Timeline {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: long), to: &timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: short), to: &timeline)
        return timeline
    }

    func testDoubleSpeedHalvesTheLengthAndKeepsTheSource() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeed(clipID: id, speed: 2, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 5, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].sourceDuration.seconds, 10, accuracy: 0.001)
        XCTAssertEqual(timeline.duration.seconds, 9, accuracy: 0.001)

        try TimelineEditor.setSpeed(clipID: id, speed: 0.5, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 20, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].sourceDuration.seconds, 10, accuracy: 0.001)
    }

    func testSpeedIsKeptWithinLimits() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeed(clipID: id, speed: 100, in: &timeline)
        XCTAssertEqual(timeline.clips[0].speed, 4)
        try TimelineEditor.setSpeed(clipID: id, speed: 0, in: &timeline)
        XCTAssertEqual(timeline.clips[0].speed, 0.25)
        XCTAssertEqual(timeline.clips[0].sourceDuration.seconds, 10, accuracy: 0.001)
    }

    func testSplitAndTrimFollowTheSpeed() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeed(clipID: id, speed: 2, in: &timeline)

        // Two seconds into a double-speed clip is four seconds into the source.
        let halves = try TimelineEditor.split(at: MediaTime(seconds: 2), in: &timeline)
        let second = try XCTUnwrap(timeline.clips.first { $0.id == halves.second })
        XCTAssertEqual(second.sourceStart.seconds, 4, accuracy: 0.001)
        XCTAssertEqual(second.duration.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(second.speed, 2)

        // The end cannot be dragged past the end of the source: 6 s of source
        // are left, which is 3 s at double speed.
        try TimelineEditor.trimTrailing(clipID: second.id, by: MediaTime(seconds: 50), mediaDuration: long.duration, in: &timeline)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 3, accuracy: 0.001)

        // Trimming one timeline second off the start skips two source seconds.
        try TimelineEditor.trimLeading(clipID: second.id, by: MediaTime(seconds: 1), in: &timeline)
        XCTAssertEqual(timeline.clips[1].sourceStart.seconds, 6, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 2, accuracy: 0.001)

        // Restoring more than there is stops at the start of the source.
        try TimelineEditor.trimLeading(clipID: second.id, by: MediaTime(ticks: -6_000_000), in: &timeline)
        XCTAssertEqual(timeline.clips[1].sourceStart.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 5, accuracy: 0.001)
    }

    func testTransitionShortensTheProject() throws {
        var timeline = try makeTimeline()
        let second = timeline.clips[1].id
        try TimelineEditor.setTransition(
            clipID: second,
            transition: ClipTransition(kind: .crossfade, duration: MediaTime(seconds: 1)),
            in: &timeline
        )
        XCTAssertEqual(timeline.overlap(beforeClipAt: 1).seconds, 1, accuracy: 0.001)
        XCTAssertEqual(timeline.duration.seconds, 13, accuracy: 0.001)
        XCTAssertEqual(timeline.startTime(ofClipAt: 0).seconds, 0, accuracy: 0.001)
        XCTAssertEqual(timeline.startTime(ofClipAt: 1).seconds, 9, accuracy: 0.001)
        XCTAssertEqual(timeline.clipIndex(containing: MediaTime(seconds: 8.9)), 0)
        // During the transition the incoming clip counts as playing.
        XCTAssertEqual(timeline.clipIndex(containing: MediaTime(seconds: 9.5)), 1)
        XCTAssertNil(timeline.clipIndex(containing: MediaTime(seconds: 13)))
    }

    func testTransitionIsNeverLongerThanHalfAClip() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.setTransition(
            clipID: timeline.clips[1].id,
            transition: ClipTransition(kind: .slide, duration: MediaTime(seconds: 60)),
            in: &timeline
        )
        // Asked for 60 s: the longest allowed is 2 s, and half of the
        // four-second clip is also 2 s.
        XCTAssertEqual(timeline.overlap(beforeClipAt: 1).seconds, 2, accuracy: 0.001)

        try TimelineEditor.trimTrailing(clipID: timeline.clips[1].id, by: MediaTime(ticks: -180_000), mediaDuration: short.duration, in: &timeline)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 1, accuracy: 0.001)
        XCTAssertEqual(timeline.overlap(beforeClipAt: 1).seconds, 0.5, accuracy: 0.001)
    }

    func testFirstClipCannotHaveATransition() throws {
        var timeline = try makeTimeline()
        XCTAssertThrowsError(try TimelineEditor.setTransition(
            clipID: timeline.clips[0].id,
            transition: ClipTransition(kind: .wipe, duration: MediaTime(seconds: 1)),
            in: &timeline
        )) {
            XCTAssertEqual($0 as? TimelineEditError, .noClipBefore)
        }
    }

    func testSplitInsideATransitionIsRefused() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.setTransition(
            clipID: timeline.clips[1].id,
            transition: ClipTransition(kind: .crossfade, duration: MediaTime(seconds: 1)),
            in: &timeline
        )
        XCTAssertThrowsError(try TimelineEditor.split(at: MediaTime(seconds: 9.5), in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .insideTransition)
        }
        // Well clear of the transition it works, and the new piece has no
        // transition of its own.
        let halves = try TimelineEditor.split(at: MediaTime(seconds: 5), in: &timeline)
        XCTAssertNil(timeline.clips.first { $0.id == halves.second }?.transitionIn)
        XCTAssertEqual(timeline.duration.seconds, 13, accuracy: 0.001)
    }

    func testUpdateClipClampsAndKeepsSourcePosition() throws {
        var timeline = try makeTimeline()
        var changed = timeline.clips[1]
        changed.sourceStart = MediaTime(seconds: 3)
        changed.volume = 0
        changed.framing.zoom = 99
        changed.framing.quarterTurns = 7
        changed.look.saturation = -4
        changed.speed = 2
        changed.transitionIn = ClipTransition(kind: .zoom, duration: MediaTime(seconds: 0.5))
        try TimelineEditor.updateClip(changed, in: &timeline)
        let result = timeline.clips[1]
        XCTAssertEqual(result.sourceStart, .zero)
        XCTAssertEqual(result.volume, 1)
        XCTAssertEqual(result.framing.zoom, ClipFraming.zoomRange.upperBound)
        XCTAssertEqual(ClipFraming.zoomRange.upperBound, 8)
        XCTAssertEqual(result.framing.quarterTurns, 3)
        XCTAssertEqual(result.look.saturation, 0)
        XCTAssertEqual(result.speed, 2)
        XCTAssertEqual(result.duration.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(result.transitionIn?.kind, .zoom)
    }

    func testClipSavedByFormatTwoGetsDefaults() throws {
        var clip = TimelineEditor.makeClip(for: long)
        clip.speed = 2
        clip.look.filter = .noir
        let data = try JSONEncoder().encode(clip)
        XCTAssertEqual(try JSONDecoder().decode(Clip.self, from: data), clip)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["speed", "framing", "look", "transitionIn"] {
            json.removeValue(forKey: key)
        }
        let old = try JSONDecoder().decode(Clip.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.speed, 1)
        XCTAssertTrue(old.framing.isDefault)
        XCTAssertTrue(old.look.isDefault)
        XCTAssertNil(old.transitionIn)
        XCTAssertEqual(old.duration, clip.duration)
    }
}

// MARK: Framing

final class FramingTests: XCTestCase {
    private let source = CGSize(width: 640, height: 360)
    private let portrait = CGSize(width: 360, height: 640)

    private func placed(_ framing: ClipFraming, in render: CGSize) -> CGRect {
        CGRect(origin: .zero, size: source).applying(CompositionBuilder.placementTransform(
            naturalSize: source, preferredTransform: .identity, renderSize: render, framing: framing
        ))
    }

    func testFillCoversTheCanvas() {
        var framing = ClipFraming()
        framing.mode = .fill
        let rect = placed(framing, in: portrait)
        XCTAssertEqual(rect.height, 640, accuracy: 0.01)
        XCTAssertEqual(rect.width, 640 * 640 / 360, accuracy: 0.01)
        XCTAssertEqual(rect.midX, 180, accuracy: 0.01)
        XCTAssertEqual(rect.midY, 320, accuracy: 0.01)
    }

    func testZoomAndOffset() {
        var framing = ClipFraming()
        framing.zoom = 2
        framing.offsetX = 0.25
        framing.offsetY = -0.5
        let rect = placed(framing, in: portrait)
        XCTAssertEqual(rect.width, 720, accuracy: 0.01)
        XCTAssertEqual(rect.midX, 180 + 90, accuracy: 0.01)
        XCTAssertEqual(rect.midY, 320 - 320, accuracy: 0.01)
    }

    func testQuarterTurnMakesALandscapeSourceFillAPortraitCanvas() {
        var framing = ClipFraming()
        framing.quarterTurns = 1
        let transform = CompositionBuilder.placementTransform(
            naturalSize: source, preferredTransform: .identity, renderSize: portrait, framing: framing
        )
        let rect = CGRect(origin: .zero, size: source).applying(transform)
        XCTAssertEqual(rect.minX, 0, accuracy: 0.01)
        XCTAssertEqual(rect.minY, 0, accuracy: 0.01)
        XCTAssertEqual(rect.width, 360, accuracy: 0.01)
        XCTAssertEqual(rect.height, 640, accuracy: 0.01)
        // Turned clockwise, the source's top-left corner ends up top-right.
        let corner = CGPoint.zero.applying(transform)
        XCTAssertEqual(corner.x, 360, accuracy: 0.01)
        XCTAssertEqual(corner.y, 0, accuracy: 0.01)
    }

    func testMirrorSwapsLeftAndRight() {
        var framing = ClipFraming()
        framing.isMirrored = true
        let transform = CompositionBuilder.placementTransform(
            naturalSize: source, preferredTransform: .identity, renderSize: source, framing: framing
        )
        let left = CGPoint(x: 0, y: 100).applying(transform)
        XCTAssertEqual(left.x, 640, accuracy: 0.01)
        XCTAssertEqual(left.y, 100, accuracy: 0.01)
    }
}

// MARK: Colour looks and transitions, drawn

final class LookAndBlendTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    private let red = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    private let blue = CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))

    /// Red, green and blue (0 to 255) of one point of an image.
    private func pixel(_ image: CIImage, _ x: CGFloat, _ y: CGFloat) -> (red: Int, green: Int, blue: Int) {
        var bytes = [UInt8](repeating: 0, count: 4)
        OverlayRenderer.ciContext.render(
            image, toBitmap: &bytes, rowBytes: 4,
            bounds: CGRect(x: x, y: y, width: 1, height: 1),
            format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }

    func testDefaultLookChangesNothing() {
        let result = pixel(LookRenderer.apply(ClipLook(), to: blue), 50, 50)
        XCTAssertEqual(result.red, 0, accuracy: 3)
        XCTAssertEqual(result.blue, 255, accuracy: 3)
    }

    func testZeroSaturationGivesGrey() {
        var look = ClipLook()
        look.saturation = 0
        let result = pixel(LookRenderer.apply(look, to: blue), 50, 50)
        XCTAssertEqual(result.red, result.blue, accuracy: 6)
        XCTAssertEqual(result.red, result.green, accuracy: 6)
    }

    func testMonoFilterGivesGrey() {
        var look = ClipLook()
        look.filter = .mono
        let result = pixel(LookRenderer.apply(look, to: red), 50, 50)
        XCTAssertEqual(result.red, result.blue, accuracy: 12)
        XCTAssertEqual(result.red, result.green, accuracy: 12)
    }

    func testWarmthMovesGreyTowardsOrangeAndBack() {
        let grey = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: frame)
        var look = ClipLook()
        look.temperature = 1
        let warm = pixel(LookRenderer.apply(look, to: grey), 50, 50)
        XCTAssertGreaterThan(warm.red, warm.blue + 20)
        look.temperature = -1
        let cool = pixel(LookRenderer.apply(look, to: grey), 50, 50)
        XCTAssertGreaterThan(cool.blue, cool.red + 20)
    }

    func testBrightnessLightens() {
        let grey = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: frame)
        var look = ClipLook()
        look.brightness = 0.3
        let before = pixel(grey, 50, 50)
        let after = pixel(LookRenderer.apply(look, to: grey), 50, 50)
        XCTAssertGreaterThan(after.green, before.green + 20)
    }

    func testEveryFilterProducesAnImageOfTheSameSize() {
        for preset in FilterPreset.allCases {
            var look = ClipLook()
            look.filter = preset
            look.vignette = 0.5
            look.sharpness = 0.5
            XCTAssertEqual(LookRenderer.apply(look, to: blue).extent, frame, "\(preset.title)")
        }
    }

    func testCrossfadeMixesBothPictures() {
        let start = pixel(FrameCompositor.blend(.crossfade, from: red, to: blue, progress: 0, frame: frame), 50, 50)
        XCTAssertGreaterThan(start.red, 240)
        XCTAssertLessThan(start.blue, 15)
        let middle = pixel(FrameCompositor.blend(.crossfade, from: red, to: blue, progress: 0.5, frame: frame), 50, 50)
        XCTAssertGreaterThan(middle.red, 60)
        XCTAssertGreaterThan(middle.blue, 60)
        let end = pixel(FrameCompositor.blend(.crossfade, from: red, to: blue, progress: 1, frame: frame), 50, 50)
        XCTAssertGreaterThan(end.blue, 240)
        XCTAssertLessThan(end.red, 15)
    }

    func testFadesPassThroughBlackAndWhite() {
        let black = pixel(FrameCompositor.blend(.fadeBlack, from: red, to: blue, progress: 0.5, frame: frame), 50, 50)
        XCTAssertLessThan(black.red + black.green + black.blue, 30)
        let white = pixel(FrameCompositor.blend(.fadeWhite, from: red, to: blue, progress: 0.5, frame: frame), 50, 50)
        XCTAssertGreaterThan(white.red, 240)
        XCTAssertGreaterThan(white.green, 240)
        XCTAssertGreaterThan(white.blue, 240)
    }

    func testWipeRevealsFromTheLeft() {
        let image = FrameCompositor.blend(.wipe, from: red, to: blue, progress: 0.5, frame: frame)
        XCTAssertGreaterThan(pixel(image, 20, 50).blue, 240)
        XCTAssertGreaterThan(pixel(image, 80, 50).red, 240)
    }

    func testSlidePushesTheOldPictureLeft() {
        let image = FrameCompositor.blend(.slide, from: red, to: blue, progress: 0.5, frame: frame)
        XCTAssertGreaterThan(pixel(image, 20, 50).red, 240)
        XCTAssertGreaterThan(pixel(image, 80, 50).blue, 240)
        XCTAssertEqual(image.extent, frame)
    }

    func testEveryTransitionStartsOnTheOldPictureAndEndsOnTheNew() {
        for kind in TransitionKind.allCases {
            let first = pixel(FrameCompositor.blend(kind, from: red, to: blue, progress: 0, frame: frame), 50, 50)
            XCTAssertGreaterThan(first.red, 230, kind.title)
            let last = pixel(FrameCompositor.blend(kind, from: red, to: blue, progress: 1, frame: frame), 50, 50)
            XCTAssertGreaterThan(last.blue, 230, kind.title)
        }
    }
}

// MARK: Presets

@MainActor
final class CreatorPresetTests: XCTestCase {
    func testPresetsAreDistinctAndComplete() {
        let ids = CreatorPreset.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(CreatorPreset.all.count, 12)
        for preset in CreatorPreset.all {
            XCTAssertFalse(preset.title.isEmpty)
            XCTAssertNotNil(ExportResolution(rawValue: preset.exportResolution), preset.title)
            XCTAssertTrue(ExportSettings.frameRates.contains(preset.exportFrameRate), preset.title)
            XCTAssertEqual(preset.look, preset.look.clamped(), preset.title)
        }
        XCTAssertEqual(CreatorPreset.find("reels")?.canvas, .portrait9x16)
        XCTAssertEqual(CreatorPreset.find("youtube")?.canvas, .landscape16x9)
        XCTAssertEqual(CreatorPreset.find("square")?.canvas, .square1x1)
        XCTAssertEqual(CreatorPreset.find("portraitPost")?.canvas, .portrait4x5)
        XCTAssertNil(CreatorPreset.find("missing"))
    }

    func testPresetMakesAnOrdinarySavedProject() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("preset-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(rootURL: root)
        let preset = try XCTUnwrap(CreatorPreset.find("marathiStory"))
        let project = try store.create(name: "गोष्ट", canvas: preset.canvas, frameRate: preset.frameRate, preset: preset)

        let loaded = try store.load(id: project.id)
        XCTAssertEqual(loaded.name, "गोष्ट")
        XCTAssertEqual(loaded.presetID, "marathiStory")
        XCTAssertEqual(loaded.guide, .shortVideo)
        XCTAssertEqual(loaded.preset?.transition, .fadeBlack)
        XCTAssertEqual(loaded.frameRate, 25)

        let plain = try store.create(name: "Plain", canvas: .landscape16x9, frameRate: 30)
        XCTAssertNil(try store.load(id: plain.id).presetID)
    }
}

// MARK: Exported files

/// Exports real files with speed changes, transitions, colour changes and
/// framing, then reads pixels back. Runs only on a Mac or macOS build machine.
@MainActor
final class Phase3ExportTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("phase3-export-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    private typealias RGB = (red: Int, green: Int, blue: Int)

    /// The colour of one pixel of one frame; `x` and `y` are fractions of the
    /// frame measured from the top-left.
    private func color(of url: URL, atSeconds seconds: Double, x: Double, y: Double) async throws -> RGB {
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
        let column = min(max(Int(x * Double(width)), 0), width - 1)
        let row = min(max(Int(y * Double(height)), 0), height - 1)
        let offset = (row * width + column) * 4
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }

    private func importClip(
        _ name: String, red: UInt8, green: UInt8, blue: UInt8, into project: inout Project
    ) async throws -> MediaItem {
        let source = root.appendingPathComponent("\(name)-\(UUID().uuidString).mov")
        try await FixtureVideo.make(at: source, width: 640, height: 360, seconds: 2, red: red, green: green, blue: blue)
        let media = try await MediaImporter.importVideo(
            at: source, originalName: name, into: store.mediaDirectory(for: project.id)
        )
        project.media.append(media)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        return media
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

    func testDoubleSpeedClipExportsAtHalfLength() async throws {
        var project = try store.create(name: "Fast", canvas: .landscape16x9, frameRate: 30)
        _ = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        try TimelineEditor.setSpeed(clipID: project.timeline.clips[0].id, speed: 2, in: &project.timeline)

        let url = try await export(project)
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.durationSeconds, 1, accuracy: 0.15)
        let middle = try await color(of: url, atSeconds: 0.5, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(middle.blue, middle.red + 80)
    }

    func testCrossfadeOverlapsTheTwoClips() async throws {
        var project = try store.create(name: "Fade", canvas: .landscape16x9, frameRate: 30)
        _ = try await importClip("red", red: 255, green: 0, blue: 0, into: &project)
        _ = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        try TimelineEditor.setTransition(
            clipID: project.timeline.clips[1].id,
            transition: ClipTransition(kind: .crossfade, duration: MediaTime(seconds: 1)),
            in: &project.timeline
        )
        XCTAssertEqual(project.timeline.duration.seconds, 3, accuracy: 0.001)

        let url = try await export(project)
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.durationSeconds, 3, accuracy: 0.2)

        let before = try await color(of: url, atSeconds: 0.5, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(before.red, before.blue + 80, "only the first clip before the transition, got \(before)")
        let during = try await color(of: url, atSeconds: 1.5, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(during.red, 50, "both clips half-way through the transition, got \(during)")
        XCTAssertGreaterThan(during.blue, 50, "both clips half-way through the transition, got \(during)")
        let after = try await color(of: url, atSeconds: 2.5, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(after.blue, after.red + 80, "only the second clip after the transition, got \(after)")
    }

    func testWipeShowsBothClipsSideBySide() async throws {
        var project = try store.create(name: "Wipe", canvas: .landscape16x9, frameRate: 30)
        _ = try await importClip("red", red: 255, green: 0, blue: 0, into: &project)
        _ = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        try TimelineEditor.setTransition(
            clipID: project.timeline.clips[1].id,
            transition: ClipTransition(kind: .wipe, duration: MediaTime(seconds: 1)),
            in: &project.timeline
        )
        let url = try await export(project)
        // Half-way: the new clip covers the left half, the old one the right.
        let left = try await color(of: url, atSeconds: 1.5, x: 0.2, y: 0.5)
        let right = try await color(of: url, atSeconds: 1.5, x: 0.8, y: 0.5)
        XCTAssertGreaterThan(left.blue, left.red + 80, "left should be the new clip, got \(left)")
        XCTAssertGreaterThan(right.red, right.blue + 80, "right should be the old clip, got \(right)")
    }

    func testColourAndFramingReachTheExport() async throws {
        // A square canvas with a wide video: first as it comes (bars above
        // and below), then filling the square, then filling it in grey.
        var project = try store.create(name: "Look", canvas: .square1x1, frameRate: 30)
        let media = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)

        var filled = project.timeline.clips[1]
        filled.framing.mode = .fill
        try TimelineEditor.updateClip(filled, in: &project.timeline)
        var grey = project.timeline.clips[2]
        grey.framing.mode = .fill
        grey.look.saturation = 0
        try TimelineEditor.updateClip(grey, in: &project.timeline)

        let url = try await export(project)
        SampleExports.keep(url, as: "02-colour-and-framing-720p")
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 720)
        XCTAssertEqual(info.height, 720)
        XCTAssertEqual(info.durationSeconds, 6, accuracy: 0.25)

        let bar = try await color(of: url, atSeconds: 1, x: 0.5, y: 0.05)
        XCTAssertLessThan(bar.red + bar.green + bar.blue, 120, "fit leaves a black bar at the top, got \(bar)")
        let fitCentre = try await color(of: url, atSeconds: 1, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(fitCentre.blue, fitCentre.red + 80)

        let top = try await color(of: url, atSeconds: 3, x: 0.5, y: 0.05)
        XCTAssertGreaterThan(top.blue, top.red + 80, "fill covers the top of the square, got \(top)")

        let greyTop = try await color(of: url, atSeconds: 5, x: 0.5, y: 0.05)
        XCTAssertLessThan(abs(greyTop.blue - greyTop.red), 40, "no colour left at zero saturation, got \(greyTop)")
        XCTAssertLessThan(abs(greyTop.blue - greyTop.green), 40, "no colour left at zero saturation, got \(greyTop)")
    }
}
