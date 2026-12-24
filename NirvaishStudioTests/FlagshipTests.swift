import CoreGraphics
import XCTest
@testable import NirvaishStudio

// Edit Doctor, MultiPublish, Private Studio and the fixes from the security
// review.

private func makeMedia(_ width: Int, _ height: Int, seconds: Double = 5, audio: Bool = true) -> MediaItem {
    MediaItem(
        id: UUID(), fileName: "\(UUID().uuidString).mov", originalName: "Video",
        duration: MediaTime(seconds: seconds), pixelWidth: width, pixelHeight: height, hasAudio: audio
    )
}

private func makeProject(_ canvas: CanvasPreset, _ media: [MediaItem]) throws -> Project {
    var project = Project(name: "Shop reel", canvas: canvas, frameRate: 30)
    project.media = media
    for item in media {
        try TimelineEditor.append(TimelineEditor.makeClip(for: item), to: &project.timeline)
    }
    return project
}

private func kinds(_ findings: [DoctorFinding]) -> [DoctorFinding.Kind] {
    findings.map(\.kind)
}

private let sharpFrame = FrameMeasure(brightness: 0.5, spread: 0.3, detail: 0.6)

final class ProjectDoctorTests: XCTestCase {
    func testAnEmptyProjectHasNothingToExport() {
        let project = Project(name: "Empty", canvas: .landscape16x9, frameRate: 30)
        let findings = ProjectDoctor.examine(project, facts: DoctorFacts())
        XCTAssertEqual(kinds(findings), [.nothingToExport])
        XCTAssertEqual(findings.first?.severity, .problem)
    }

    func testAHealthyProjectHasNoFindings() throws {
        let item = makeMedia(1920, 1080)
        let project = try makeProject(.landscape16x9, [item])
        var facts = DoctorFacts()
        facts.clips[project.timeline.clips[0].id] = ClipMeasure(
            frames: [sharpFrame, sharpFrame, sharpFrame],
            sound: SoundMeasure(levels: [Float](repeating: 0.2, count: 100))
        )
        facts.storageNeeded = 200
        facts.storageAvailable = 10_000
        XCTAssertEqual(ProjectDoctor.examine(project, facts: facts), [])
    }

    func testAMissingFileIsAProblemAndComesFirst() throws {
        let item = makeMedia(1920, 1080, audio: false)
        let project = try makeProject(.landscape16x9, [item])
        var facts = DoctorFacts()
        facts.missingMediaIDs = [item.id]
        let findings = ProjectDoctor.examine(project, facts: facts)
        XCTAssertEqual(findings.first?.kind, .missingMedia)
        XCTAssertEqual(findings.first?.severity, .problem)
        XCTAssertEqual(findings.first?.target, .clip(project.timeline.clips[0].id))
        // The silent video is only worth a look, so it comes after.
        XCTAssertEqual(findings.last?.kind, .noSound)
    }

    func testTooLittleStorageIsReportedWithBothFigures() throws {
        let project = try makeProject(.landscape16x9, [makeMedia(1920, 1080)])
        var facts = DoctorFacts()
        facts.storageNeeded = 300 * 1_048_576
        facts.storageAvailable = 120 * 1_048_576
        let finding = ProjectDoctor.examine(project, facts: facts).first { $0.kind == .lowStorage }
        XCTAssertNotNil(finding)
        XCTAssertTrue(finding?.detail.contains("300 MB") ?? false)
        XCTAssertTrue(finding?.detail.contains("120 MB") ?? false)

        facts.storageAvailable = 301 * 1_048_576
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.lowStorage))
        // When the phone does not say how much is free, nothing is claimed.
        facts.storageAvailable = nil
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.lowStorage))
    }

    func testATitleNearTheEdgeIsFoundAndMovedInside() throws {
        var project = try makeProject(.portrait9x16, [makeMedia(1080, 1920)])
        project.guide = .shortVideo
        let id = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Sale today")), at: .zero, size: Overlay.defaultTextSize, in: &project.timeline
        )
        project.timeline.overlays[0].centerY = 0.95
        project.timeline.overlays[0].centerX = 0.97

        let finding = ProjectDoctor.examine(project, facts: DoctorFacts()).first { $0.kind == .textOutsideSafeArea }
        XCTAssertEqual(finding?.severity, .warning)
        XCTAssertEqual(finding?.target, .overlay(id))
        XCTAssertEqual(finding?.fix, .moveIntoSafeArea(overlayID: id))
        XCTAssertTrue(finding?.title.contains("Sale today") ?? false)

        var timeline = project.timeline
        XCTAssertTrue(try ProjectDoctor.apply(.moveIntoSafeArea(overlayID: id), to: project, in: &timeline))
        // The short-video margins are 22 % at the bottom and 15 % on the right.
        XCTAssertEqual(timeline.overlays[0].centerY, 0.78, accuracy: 0.0001)
        XCTAssertEqual(timeline.overlays[0].centerX, 0.85, accuracy: 0.0001)
        project.timeline = timeline
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: DoctorFacts())).contains(.textOutsideSafeArea))
        // Asking again changes nothing.
        XCTAssertFalse(try ProjectDoctor.apply(.moveIntoSafeArea(overlayID: id), to: project, in: &timeline))
    }

    func testAnAnimatedTitleIsJudgedByItsKeyframes() throws {
        var project = try makeProject(.landscape16x9, [makeMedia(1920, 1080)])
        let id = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Hello")), at: .zero, size: Overlay.defaultTextSize, in: &project.timeline
        )
        var inside = project.timeline.overlays[0].baseState
        inside.centerY = 0.5
        var outside = inside
        outside.centerY = 0.99
        try TimelineEditor.setKeyframe(overlayID: id, at: .zero, state: inside, in: &project.timeline)
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 1), state: outside, in: &project.timeline)
        XCTAssertTrue(kinds(ProjectDoctor.examine(project, facts: DoctorFacts())).contains(.textOutsideSafeArea))

        var timeline = project.timeline
        try ProjectDoctor.apply(.moveIntoSafeArea(overlayID: id), to: project, in: &timeline)
        XCTAssertEqual(timeline.overlays[0].keyframes.count, 2)
        for keyframe in timeline.overlays[0].keyframes {
            XCTAssertTrue(ProjectDoctor.isInside(.titleSafe, x: keyframe.state.centerX, y: keyframe.state.centerY))
        }
    }

    func testAWideVideoInATallFrameLeavesBarsUntilItFills() throws {
        var project = try makeProject(.portrait9x16, [makeMedia(1920, 1080), makeMedia(1080, 1920)])
        let wide = project.timeline.clips[0].id
        let finding = ProjectDoctor.examine(project, facts: DoctorFacts()).first { $0.kind == .bars }
        XCTAssertEqual(finding?.severity, .note)
        // Only the wide clip: the tall one already matches the frame.
        XCTAssertEqual(finding?.fix, .fillFrame(clipIDs: [wide]))

        var timeline = project.timeline
        XCTAssertTrue(try ProjectDoctor.apply(.fillFrame(clipIDs: [wide]), to: project, in: &timeline))
        XCTAssertEqual(timeline.clips[0].framing.mode, .fill)
        XCTAssertEqual(timeline.clips[1].framing.mode, .fit)
        project.timeline = timeline
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: DoctorFacts())).contains(.bars))
    }

    func testBlackDarkAndSoftClipsAreToldApart() throws {
        var project = try makeProject(
            .landscape16x9,
            [makeMedia(1920, 1080), makeMedia(1920, 1080), makeMedia(1920, 1080), makeMedia(1920, 1080)]
        )
        let ids = project.timeline.clips.map(\.id)
        var facts = DoctorFacts()
        let sound = SoundMeasure(levels: [Float](repeating: 0.2, count: 100))
        facts.clips[ids[0]] = ClipMeasure(frames: [FrameMeasure(brightness: 0.01, spread: 0, detail: 0)], sound: sound)
        facts.clips[ids[1]] = ClipMeasure(frames: [FrameMeasure(brightness: 0.1, spread: 0.05, detail: 0.2)], sound: sound)
        facts.clips[ids[2]] = ClipMeasure(frames: [FrameMeasure(brightness: 0.5, spread: 0.2, detail: 0.02)], sound: sound)
        facts.clips[ids[3]] = ClipMeasure(frames: [sharpFrame], sound: sound)

        let findings = ProjectDoctor.examine(project, facts: facts)
        XCTAssertEqual(findings.first { $0.kind == .blackClip }?.target, .clip(ids[0]))
        XCTAssertEqual(findings.first { $0.kind == .darkClip }?.target, .clip(ids[1]))
        XCTAssertEqual(findings.first { $0.kind == .softClip }?.target, .clip(ids[2]))
        XCTAssertEqual(findings.count, 3)
        // Black is likely to show, so it is listed before the notes.
        XCTAssertEqual(findings.first?.kind, .blackClip)

        // Brightening the dark clip is one edit, and it is then left alone.
        var timeline = project.timeline
        XCTAssertTrue(try ProjectDoctor.apply(.brighten(clipID: ids[1]), to: project, in: &timeline))
        XCTAssertEqual(timeline.clips[1].look.exposure, ProjectDoctor.brightenStops, accuracy: 0.0001)
        project.timeline = timeline
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.darkClip))
    }

    func testAClipIsOnlySoftWhenEveryFrameLookedAtIs() throws {
        let project = try makeProject(.landscape16x9, [makeMedia(1920, 1080, audio: false)])
        var facts = DoctorFacts()
        let soft = FrameMeasure(brightness: 0.5, spread: 0.2, detail: 0.02)
        facts.clips[project.timeline.clips[0].id] = ClipMeasure(frames: [soft, sharpFrame, soft])
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.softClip))
        // A plain picture has nothing in it to be sharp, so it is not judged.
        let plain = FrameMeasure(brightness: 0.5, spread: 0.01, detail: 0)
        facts.clips[project.timeline.clips[0].id] = ClipMeasure(frames: [plain, plain])
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.softClip))
    }

    func testAProjectWithNothingAudibleSaysSo() throws {
        var project = try makeProject(.landscape16x9, [makeMedia(1920, 1080, audio: true)])
        XCTAssertTrue(ProjectDoctor.hasAudibleSound(project))
        project.timeline.clips[0].isMuted = true
        XCTAssertFalse(ProjectDoctor.hasAudibleSound(project))
        XCTAssertEqual(kinds(ProjectDoctor.examine(project, facts: DoctorFacts())), [.noSound])

        // A muted row is as silent as a muted clip.
        project.timeline.clips[0].isMuted = false
        project.timeline.setState(RowState(isMuted: true), of: .main)
        XCTAssertFalse(ProjectDoctor.hasAudibleSound(project))
    }

    func testDistortedSilentAndPausedSoundAreReported() throws {
        let project = try makeProject(
            .landscape16x9, [makeMedia(1920, 1080), makeMedia(1920, 1080), makeMedia(1920, 1080)]
        )
        let ids = project.timeline.clips.map(\.id)
        var facts = DoctorFacts()
        let loud = [Float](repeating: 0.2, count: 20)
        facts.clips[ids[0]] = ClipMeasure(sound: SoundMeasure(levels: loud + loud, clippedShare: 0.01))
        facts.clips[ids[1]] = ClipMeasure(sound: SoundMeasure(levels: [Float](repeating: 0, count: 40)))
        facts.clips[ids[2]] = ClipMeasure(
            sound: SoundMeasure(levels: loud + [Float](repeating: 0, count: 80) + loud)
        )
        let findings = ProjectDoctor.examine(project, facts: facts)
        XCTAssertEqual(findings.first { $0.kind == .distortedSound }?.target, .clip(ids[0]))
        XCTAssertEqual(findings.first { $0.kind == .silentClip }?.target, .clip(ids[1]))
        let pause = findings.first { $0.kind == .longSilence }
        XCTAssertEqual(pause?.target, .clip(ids[2]))
        XCTAssertTrue(pause?.title.contains("4 seconds") ?? false)
        XCTAssertEqual(ProjectDoctor.longestSilence(SoundMeasure(levels: loud)), 0)
    }

    func testOneClipMuchQuieterThanAnotherIsReported() throws {
        var project = try makeProject(.landscape16x9, [makeMedia(1920, 1080), makeMedia(1920, 1080)])
        let ids = project.timeline.clips.map(\.id)
        var facts = DoctorFacts()
        facts.clips[ids[0]] = ClipMeasure(sound: SoundMeasure(levels: [Float](repeating: 0.4, count: 40)))
        facts.clips[ids[1]] = ClipMeasure(sound: SoundMeasure(levels: [Float](repeating: 0.05, count: 40)))
        let finding = ProjectDoctor.examine(project, facts: facts).first { $0.kind == .unevenVolume }
        XCTAssertEqual(finding?.target, .clip(ids[1]))

        // Turned up to match, the difference is gone.
        project.timeline.clips[1].volume = 2
        project.timeline.clips[0].volume = 0.4
        XCTAssertFalse(kinds(ProjectDoctor.examine(project, facts: facts)).contains(.unevenVolume))
    }

    func testAFinishedFileIsComparedWithWhatWasAsked() throws {
        let project = try makeProject(.portrait9x16, [makeMedia(1080, 1920, seconds: 5)])
        var settings = ExportSettings()
        settings.resolution = .p1080
        settings.frameRate = 30
        let expectation = ExportExpectation(project: project, settings: settings)
        XCTAssertEqual(expectation.width, 1080)
        XCTAssertEqual(expectation.height, 1920)
        XCTAssertEqual(expectation.durationSeconds, 5, accuracy: 0.001)
        XCTAssertTrue(expectation.hasSound)

        let good = ExportedFileInfo(
            durationSeconds: 5.03, width: 1080, height: 1920, frameRate: 30, hasAudio: true, fileSizeBytes: 900_000
        )
        XCTAssertEqual(expectation.differences(from: good), [])

        let bad = ExportedFileInfo(
            durationSeconds: 3.2, width: 720, height: 1280, frameRate: 24, hasAudio: false, fileSizeBytes: 0
        )
        XCTAssertEqual(expectation.differences(from: bad).count, 5)
    }
}

final class FrameMeasurerTests: XCTestCase {
    func testAPlainBlackPictureMeasuresAsBlack() throws {
        let measure = try XCTUnwrap(FrameMeasurer.measure(grey: [UInt8](repeating: 0, count: 64 * 36), width: 64, height: 36))
        XCTAssertEqual(measure.brightness, 0, accuracy: 0.0001)
        XCTAssertEqual(measure.spread, 0, accuracy: 0.0001)
        XCTAssertEqual(measure.detail, 0, accuracy: 0.0001)
        XCTAssertLessThan(measure.brightness, ProjectDoctor.blackBrightness)
    }

    func testACheckerboardIsSharpAndASmoothSlopeIsNot() throws {
        let width = 256
        let height = 64
        var board = [UInt8](repeating: 0, count: width * height)
        var slope = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                board[y * width + x] = ((x / 8) + (y / 8)) % 2 == 0 ? 255 : 0
                slope[y * width + x] = UInt8(x)
            }
        }
        let sharp = try XCTUnwrap(FrameMeasurer.measure(grey: board, width: width, height: height))
        XCTAssertEqual(sharp.brightness, 0.5, accuracy: 0.01)
        XCTAssertEqual(sharp.detail, 1, accuracy: 0.0001)
        XCTAssertGreaterThan(sharp.detail, ProjectDoctor.softDetailRatio * sharp.spread)

        let smooth = try XCTUnwrap(FrameMeasurer.measure(grey: slope, width: width, height: height))
        XCTAssertGreaterThan(smooth.spread, ProjectDoctor.softMinimumSpread)
        XCTAssertLessThan(smooth.detail, ProjectDoctor.softDetailRatio * smooth.spread)
    }

    func testARealPictureIsDrawnAndMeasured() throws {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 320, height: 180, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 180))
        let white = try XCTUnwrap(context.makeImage())
        let bright = try XCTUnwrap(FrameMeasurer.measure(white))
        XCTAssertGreaterThan(bright.brightness, 0.95)

        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 160, height: 180))
        let half = try XCTUnwrap(FrameMeasurer.measure(try XCTUnwrap(context.makeImage())))
        XCTAssertEqual(half.brightness, 0.5, accuracy: 0.05)
        XCTAssertGreaterThan(half.spread, 0.4)
    }

    func testTooSmallAPictureIsNotMeasured() {
        XCTAssertNil(FrameMeasurer.measure(grey: [0], width: 1, height: 1))
        XCTAssertNil(FrameMeasurer.measure(grey: [0, 0], width: 4, height: 4))
    }
}

final class ProjectVariantTests: XCTestCase {
    private func reel() throws -> CreatorPreset { try XCTUnwrap(CreatorPreset.find("reels")) }

    func testEveryTargetExists() {
        XCTAssertEqual(ProjectVariant.targets.map(\.id), ProjectVariant.targetIDs)
    }

    func testALandscapeProjectBecomesAReelThatFillsTheFrame() throws {
        var project = try makeProject(.landscape16x9, [makeMedia(1920, 1080)])
        project.timeline.clips[0].framing.offsetX = 3
        let original = project
        let version = ProjectVariant.make(from: project, for: try reel(), framing: .fill)

        XCTAssertEqual(version.canvas, .portrait9x16)
        XCTAssertEqual(version.presetID, "reels")
        XCTAssertEqual(version.guide, .shortVideo)
        XCTAssertEqual(version.name, "Shop reel – Instagram Reel")
        XCTAssertEqual(version.timeline.duration, project.timeline.duration)
        XCTAssertEqual(version.timeline.clips[0].framing.mode, .fill)
        // The picture cannot be pushed so far that a gap opens.
        let geometry = PictureGeometry(
            pixelWidth: 1920, pixelHeight: 1080, framing: version.timeline.clips[0].framing,
            canvasAspect: CanvasPreset.portrait9x16.aspect
        )
        let limit = geometry.offsetLimits(zoom: version.timeline.clips[0].framing.zoom)
        XCTAssertLessThanOrEqual(abs(version.timeline.clips[0].framing.offsetX), limit.x + 0.0001)
        XCTAssertTrue(ProjectDoctor.clipsLeavingBars(version).isEmpty)
        // The original is not touched.
        XCTAssertEqual(project.timeline, original.timeline)
        XCTAssertEqual(project.canvas, original.canvas)
    }

    func testShowingTheWholePictureKeepsItWhole() throws {
        let project = try makeProject(.landscape16x9, [makeMedia(1920, 1080)])
        let version = ProjectVariant.make(from: project, for: try reel(), framing: .fit)
        XCTAssertEqual(version.timeline.clips[0].framing.mode, .fit)
        XCTAssertEqual(ProjectDoctor.clipsLeavingBars(version).count, 1)
    }

    func testTitlesAreBroughtInsideTheNewSafeAreaAndMadeSmaller() throws {
        var project = try makeProject(.landscape16x9, [makeMedia(1920, 1080)])
        _ = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "New arrivals")), at: .zero, size: 0.1, in: &project.timeline
        )
        project.timeline.overlays[0].centerY = 0.95
        let version = ProjectVariant.make(from: project, for: try reel(), framing: .fill)
        let title = version.timeline.overlays[0]
        XCTAssertTrue(ProjectDoctor.isInside(.shortVideo, x: title.centerX, y: title.centerY))
        XCTAssertEqual(title.size, 0.06, accuracy: 0.0001)
        XCTAssertFalse(kinds(ProjectDoctor.examine(version, facts: DoctorFacts())).contains(.textOutsideSafeArea))
    }

    func testTitlesNeverGrowAndNeverShrinkBelowSixtyPercent() {
        XCTAssertEqual(ProjectVariant.textScale(from: .portrait9x16, to: .landscape16x9), 1)
        XCTAssertEqual(ProjectVariant.textScale(from: .landscape16x9, to: .landscape16x9), 1)
        XCTAssertEqual(ProjectVariant.textScale(from: .landscape16x9, to: .portrait9x16), 0.6, accuracy: 0.0001)
        XCTAssertEqual(ProjectVariant.textScale(from: .landscape16x9, to: .square1x1), 0.75, accuracy: 0.0001)
    }

    func testTheSameShapeOnlyChangesNameAndMargins() throws {
        let project = try makeProject(.portrait9x16, [makeMedia(1080, 1920)])
        let version = ProjectVariant.make(from: project, for: try reel(), framing: .fill)
        XCTAssertEqual(version.timeline, project.timeline)
        XCTAssertEqual(version.guide, .shortVideo)
        XCTAssertTrue(ProjectVariant.isSameShape(project, as: try reel()))
    }
}

@MainActor
final class HardeningTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hardening-tests-\(UUID().uuidString)", isDirectory: true)
        store = ProjectStore(rootURL: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func projectFile(_ id: UUID) -> URL {
        store.directory(for: id).appendingPathComponent("project.json")
    }

    func testTimeArithmeticStopsAtTheLimitInsteadOfTrapping() {
        let most = MediaTime(ticks: .max)
        let least = MediaTime(ticks: .min)
        XCTAssertEqual((most + MediaTime(ticks: 1)).ticks, .max)
        XCTAssertEqual((least - MediaTime(ticks: 1)).ticks, .min)
        XCTAssertEqual((most - MediaTime(ticks: -1)).ticks, .max)
        var running = most
        running += MediaTime(ticks: 10)
        XCTAssertEqual(running.ticks, .max)
        XCTAssertEqual(most.scaled(by: 4).ticks, .max)
        XCTAssertEqual(MediaTime(seconds: 1e300).ticks, .max)
        XCTAssertEqual(MediaTime(seconds: -1e300).ticks, .min)
        XCTAssertEqual(MediaTime(ticks: 100).scaled(by: .nan), .zero)
        // Ordinary sums are unchanged.
        XCTAssertEqual((MediaTime(seconds: 1.5) + MediaTime(seconds: 2)).seconds, 3.5, accuracy: 0.0001)
    }

    func testOnlyPlainFileNamesAreAccepted() {
        XCTAssertTrue(MediaItem.isSafeFileName("clip-1.mov"))
        XCTAssertTrue(MediaItem.isSafeFileName("नमस्कार.mov"))
        for name in ["", "../project.json", "../../other", "a/b.mov", "a\\b.mov", ".hidden", "..", "/etc/hosts"] {
            XCTAssertFalse(MediaItem.isSafeFileName(name), name)
        }
    }

    func testAProjectFileThatPointsOutsideItsFolderIsRefused() throws {
        var project = try store.create(name: "Tampered", canvas: .landscape16x9, frameRate: 30)
        project.media = [makeMedia(640, 360)]
        project.media[0].fileName = "safe-name.mov"
        try store.save(project)
        XCTAssertNoThrow(try store.load(id: project.id))

        let url = projectFile(project.id)
        let text = try XCTUnwrap(String(data: Data(contentsOf: url), encoding: .utf8))
        XCTAssertTrue(text.contains("safe-name.mov"))
        try Data(text.replacingOccurrences(of: "safe-name.mov", with: "../project.json").utf8).write(to: url)
        XCTAssertThrowsError(try store.load(id: project.id))

        // It is counted as unreadable, and can be removed with its folder.
        store.refresh()
        XCTAssertEqual(store.unreadableCount, 1)
        XCTAssertEqual(store.summaries.count, 0)
        XCTAssertEqual(store.deleteUnreadable(), 1)
        XCTAssertEqual(store.unreadableCount, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory(for: project.id).path))
    }

    func testTheFolderDecidesWhichProjectAFileIs() throws {
        let first = try store.create(name: "First", canvas: .landscape16x9, frameRate: 30)
        // A second folder holding a copy of the first project's file, as an
        // interrupted duplicate could have left.
        let strayID = UUID()
        try FileManager.default.createDirectory(at: store.directory(for: strayID), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: projectFile(first.id), to: projectFile(strayID))

        XCTAssertEqual(try store.load(id: strayID).id, strayID)
        store.refresh()
        XCTAssertEqual(Set(store.summaries.map(\.id)), [first.id, strayID])
        // Deleting the stray one leaves the first where it was.
        try store.delete(id: strayID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: projectFile(first.id).path))
        XCTAssertNoThrow(try store.load(id: first.id))
    }

    func testAVersionIsASeparateProjectWithItsOwnFiles() throws {
        var project = try store.create(name: "Diwali offer", canvas: .landscape16x9, frameRate: 30)
        let item = makeMedia(1920, 1080)
        project.media = [item]
        try TimelineEditor.append(TimelineEditor.makeClip(for: item), to: &project.timeline)
        try store.save(project)
        let file = store.mediaDirectory(for: project.id).appendingPathComponent(item.fileName)
        try Data([9, 8, 7]).write(to: file)

        let preset = try XCTUnwrap(CreatorPreset.find("shorts"))
        let version = try store.makeVersion(of: project.id, for: preset, framing: .fill)
        XCTAssertNotEqual(version.id, project.id)
        XCTAssertEqual(version.name, "Diwali offer – YouTube Short")
        XCTAssertEqual(store.summaries.count, 2)
        let copied = store.mediaDirectory(for: version.id).appendingPathComponent(item.fileName)
        XCTAssertEqual(try Data(contentsOf: copied), Data([9, 8, 7]))

        // Read back from disk it is the tall version; the original is as it was.
        let reopened = ProjectStore(rootURL: root)
        XCTAssertEqual(try reopened.load(id: version.id).canvas, .portrait9x16)
        XCTAssertEqual(try reopened.load(id: version.id).timeline.clips[0].framing.mode, .fill)
        XCTAssertEqual(try reopened.load(id: project.id).canvas, .landscape16x9)
        XCTAssertEqual(try reopened.load(id: project.id).timeline, project.timeline)

        // Deleting the version does not take the original's file with it.
        try store.delete(id: version.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testAVersionOfAProjectThatIsNotThereLeavesNothingBehind() throws {
        let before = try FileManager.default.contentsOfDirectory(atPath: root.path).count
        let preset = try XCTUnwrap(CreatorPreset.find("square"))
        XCTAssertThrowsError(try store.makeVersion(of: UUID(), for: preset, framing: .fit))
        XCTAssertThrowsError(try store.writeCopy(of: UUID(), as: Project(name: "Ghost", canvas: .square1x1, frameRate: 30)))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).count, before)
        XCTAssertEqual(store.summaries.count, 0)
    }

    func testABackupOfTheProjectFileIsKept() throws {
        let project = try store.create(name: "Keep me", canvas: .landscape16x9, frameRate: 30)
        store.keepBackup(of: project.id)
        let backup = store.directory(for: project.id).appendingPathComponent("project.backup.json")
        XCTAssertEqual(try Data(contentsOf: backup), try Data(contentsOf: projectFile(project.id)))
        // The backup is not mistaken for a project.
        store.refresh()
        XCTAssertEqual(store.summaries.count, 1)
    }

    func testProjectsSizeCountsTheFilesInside() throws {
        let project = try store.create(name: "Sized", canvas: .landscape16x9, frameRate: 30)
        let empty = store.projectsSizeBytes()
        try Data(repeating: 1, count: 4_096).write(
            to: store.mediaDirectory(for: project.id).appendingPathComponent("clip.mov")
        )
        XCTAssertEqual(store.projectsSizeBytes() - empty, 4_096)
    }

    func testOnlyTheAppsWorkingFilesAreSweptAway() throws {
        let folder = root.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["voice-1.m4a", "picked-2.mov", "photo-3.mov", "reverse-4.mov", "speech-5.m4a", "keep.txt", "my-voice-note.m4a"] {
            try Data([1]).write(to: folder.appendingPathComponent(name))
        }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Exports"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("photo-folder"), withIntermediateDirectories: true)

        XCTAssertEqual(Housekeeping.sweepWorkingFiles(in: folder), 5)
        let left = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        XCTAssertEqual(left, ["keep.txt", "my-voice-note.m4a", "Exports", "photo-folder"])
        XCTAssertEqual(Housekeeping.sweepWorkingFiles(in: folder), 0)
    }

    func testPrivateStudioSaysSomethingForEveryPermissionTheAppDeclares() {
        XCTAssertEqual(PrivateStudio.permissions.map(\.id), ["microphone", "speech", "photos"])
        XCTAssertEqual(Set(PrivateStudio.statements.map(\.id)).count, PrivateStudio.statements.count)
        for statement in PrivateStudio.statements + PrivateStudio.leaving {
            XCTAssertFalse(statement.title.isEmpty)
            XCTAssertFalse(statement.detail.isEmpty)
        }
        // Backups are the one way projects leave the phone without a tap; the page must say so.
        XCTAssertTrue(PrivateStudio.leaving.contains { $0.id == "backup" })
        let titles = [PermissionState.notAsked, .allowed, .refused, .restricted].map(\.title)
        XCTAssertEqual(Set(titles).count, 4)
        XCTAssertEqual(Set(PrivacyPolicyView.parts.map(\.id)).count, PrivacyPolicyView.parts.count)
        // The parts the published policy has; the in-app copy must not fall behind it again.
        XCTAssertEqual(
            PrivacyPolicyView.parts.map(\.id),
            ["about", "collect", "stored", "permissions", "leaves", "keep", "children", "apple", "write", "changes"]
        )
        let permissions = PrivacyPolicyView.parts.first { $0.id == "permissions" }?.text ?? ""
        XCTAssertTrue(permissions.contains("never asked for"))
    }
}

/// Edit Doctor measuring real files written for the test.
@MainActor
final class ProjectExaminerTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("examiner-tests-\(UUID().uuidString)", isDirectory: true)
        store = ProjectStore(rootURL: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testBlackDarkAndBrightVideosAreMeasuredFromTheirFiles() async throws {
        var project = try store.create(name: "Measured", canvas: .landscape16x9, frameRate: 30)
        let directory = store.mediaDirectory(for: project.id)
        let shades: [(String, UInt8)] = [("black.mov", 0), ("dark.mov", 28), ("bright.mov", 200)]
        for (name, shade) in shades {
            let source = root.appendingPathComponent(name)
            try await FixtureVideo.make(
                at: source, width: 640, height: 360, seconds: 2, red: shade, green: shade, blue: shade
            )
            let item = try await MediaImporter.importVideo(at: source, originalName: name, into: directory)
            project.media.append(item)
            try TimelineEditor.append(TimelineEditor.makeClip(for: item), to: &project.timeline)
        }
        let ids = project.timeline.clips.map(\.id)

        let facts = await ProjectExaminer.facts(for: project, mediaDirectory: directory)
        XCTAssertTrue(facts.missingMediaIDs.isEmpty)
        XCTAssertEqual(facts.unmeasuredClips, 0)
        XCTAssertGreaterThan(facts.storageNeeded ?? 0, 100 * 1_048_576)
        for id in ids {
            XCTAssertEqual(facts.clips[id]?.frames.count, ProjectExaminer.framePositions.count)
            // The fixtures have no sound track.
            XCTAssertNil(facts.clips[id]?.sound)
        }
        let levels = ids.map { facts.clips[$0]?.frames.first?.brightness ?? -1 }
        print("PERF|Edit Doctor measured brightness of black, dark and bright fixtures|\(levels)")
        XCTAssertLessThan(levels[0], ProjectDoctor.blackBrightness)
        XCTAssertGreaterThan(levels[1], ProjectDoctor.blackBrightness)
        XCTAssertLessThan(levels[1], ProjectDoctor.darkBrightness)
        XCTAssertGreaterThan(levels[2], 0.6)

        let findings = ProjectDoctor.examine(project, facts: facts)
        XCTAssertEqual(findings.first { $0.kind == .blackClip }?.target, .clip(ids[0]))
        XCTAssertEqual(findings.first { $0.kind == .darkClip }?.target, .clip(ids[1]))
        XCTAssertFalse(findings.contains { $0.target == .clip(ids[2]) })
        XCTAssertTrue(findings.contains { $0.kind == .noSound })

        // A file that has gone is found by looking for it.
        try FileManager.default.removeItem(at: directory.appendingPathComponent(project.media[2].fileName))
        let after = await ProjectExaminer.facts(for: project, mediaDirectory: directory)
        XCTAssertEqual(after.missingMediaIDs, [project.media[2].id])
        XCTAssertEqual(ProjectDoctor.examine(project, facts: after).first?.kind, .missingMedia)
    }
}

/// A project far larger than a person is likely to make, put through the
/// new features. The timings are printed as "PERF|" lines; they come from a
/// simulator on a shared build machine and say nothing about an iPhone.
@MainActor
final class FlagshipStressTests: XCTestCase {
    func testThreeHundredClipsAndSixtyTitles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("stress-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(rootURL: root)

        var project = try store.create(name: "Stress", canvas: .landscape16x9, frameRate: 30)
        let items = (0..<300).map { _ in makeMedia(1920, 1080, seconds: 2) }
        project.media = items
        for item in items {
            try TimelineEditor.append(TimelineEditor.makeClip(for: item), to: &project.timeline)
        }
        for index in 0..<60 {
            _ = try TimelineEditor.addOverlay(
                .text(TextStyle(text: "Title \(index)")), at: MediaTime(seconds: Double(index) * 9),
                size: Overlay.defaultTextSize, in: &project.timeline
            )
            project.timeline.overlays[index].centerY = index.isMultiple(of: 2) ? 0.5 : 0.98
        }
        var facts = DoctorFacts()
        for (index, clip) in project.timeline.clips.enumerated() {
            let level: Float = index.isMultiple(of: 7) ? 0.02 : 0.25
            facts.clips[clip.id] = ClipMeasure(
                frames: [sharpFrame, sharpFrame, sharpFrame],
                sound: SoundMeasure(levels: [Float](repeating: level, count: 200))
            )
        }

        var start = Date()
        let findings = ProjectDoctor.examine(project, facts: facts)
        print(String(format: "PERF|Edit Doctor rules over 300 clips and 60 titles|%.3f|milliseconds", Date().timeIntervalSince(start) * 1_000))
        // Thirty titles sit outside the safe area, and each is found once.
        XCTAssertEqual(findings.filter { $0.kind == .textOutsideSafeArea }.count, 30)
        XCTAssertEqual(Set(findings.map(\.id)).count, findings.count, "two findings share an id")

        // Every fix offered can be applied, and afterwards none is offered again.
        var timeline = project.timeline
        for finding in findings {
            if let fix = finding.fix { try ProjectDoctor.apply(fix, to: project, in: &timeline) }
        }
        project.timeline = timeline
        XCTAssertFalse(ProjectDoctor.examine(project, facts: facts).contains { $0.kind == .textOutsideSafeArea })
        XCTAssertEqual(project.timeline.clips.count, 300)

        start = Date()
        try store.save(project)
        print(String(format: "PERF|saving a project of 300 clips and 60 titles|%.3f|milliseconds", Date().timeIntervalSince(start) * 1_000))

        start = Date()
        let presets = ProjectVariant.targets
        for preset in presets {
            let version = try store.makeVersion(of: project.id, for: preset, framing: .fill)
            XCTAssertEqual(version.timeline.clips.count, 300)
            XCTAssertEqual(version.timeline.overlays.count, 60)
            XCTAssertEqual(version.timeline.duration, project.timeline.duration)
        }
        print(String(format: "PERF|making %d versions of a project of 300 clips (no media files)|%.3f|milliseconds", presets.count, Date().timeIntervalSince(start) * 1_000))

        start = Date()
        let reopened = ProjectStore(rootURL: root)
        print(String(format: "PERF|listing %d projects of 300 clips at launch|%.3f|milliseconds", presets.count + 1, Date().timeIntervalSince(start) * 1_000))
        XCTAssertEqual(reopened.summaries.count, presets.count + 1)
        XCTAssertEqual(reopened.unreadableCount, 0)
        XCTAssertEqual(try reopened.load(id: project.id).timeline, project.timeline)
    }
}
