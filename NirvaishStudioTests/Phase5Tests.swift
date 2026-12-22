import AVFoundation
import UIKit
import XCTest
@testable import NirvaishStudio

/// Awkward projects and files, and how long the heavy operations take.
///
/// The timings are printed as lines beginning "PERF|". They are measured in
/// an iPhone simulator on a build machine, so they say whether something is
/// badly slow, not how a real iPhone performs.
@MainActor
final class EdgeCaseAndSpeedTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("phase5-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    // MARK: Helpers

    private func report(_ name: String, _ value: Double, _ unit: String) {
        print(String(format: "PERF|%@|%.3f|%@", name, value, unit))
    }

    private func importVideo(
        _ name: String, width: Int = 640, height: Int = 360, seconds: Double,
        red: UInt8, green: UInt8, blue: UInt8, into project: inout Project
    ) async throws -> MediaItem {
        let source = root.appendingPathComponent("\(name)-\(UUID().uuidString).mov")
        try await FixtureVideo.make(at: source, width: width, height: height, seconds: seconds, red: red, green: green, blue: blue)
        let media = try await MediaImporter.importVideo(
            at: source, originalName: name, into: store.mediaDirectory(for: project.id)
        )
        project.media.append(media)
        return media
    }

    private func export(_ project: Project, resolution: ExportResolution) async throws -> URL {
        var settings = ExportSettings()
        settings.resolution = resolution
        settings.frameRate = 30
        settings.codec = .h264
        settings.container = .mp4
        return try await ExportService.export(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            settings: settings
        ) { _ in }
    }

    // MARK: Awkward projects

    func testThirtyVeryShortClipsExportAtTheRightLength() async throws {
        var project = try store.create(name: "Short clips", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo("green", seconds: 2, red: 0, green: 200, blue: 0, into: &project)
        for index in 0..<30 {
            let clip = Clip(
                mediaID: media.id,
                sourceStart: MediaTime(seconds: Double(index) * 0.05),
                duration: MediaTime(seconds: 0.2)
            )
            try TimelineEditor.append(clip, to: &project.timeline)
        }
        XCTAssertEqual(project.timeline.duration.seconds, 6, accuracy: 0.001)

        let began = Date()
        let url = try await export(project, resolution: .p480)
        report("export 30 clips of 0.2 s, 480p, 6 s of video", Date().timeIntervalSince(began), "seconds")
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.durationSeconds, 6, accuracy: 0.2)
        XCTAssertEqual(info.height, 480)
    }

    func testUprightAndWideClipsShareOneVideo() async throws {
        var project = try store.create(name: "Mixed", canvas: .square1x1, frameRate: 30)
        let wide = try await importVideo("wide", width: 640, height: 360, seconds: 1, red: 200, green: 0, blue: 0, into: &project)
        let tall = try await importVideo("tall", width: 360, height: 640, seconds: 1, red: 0, green: 0, blue: 200, into: &project)
        let small = try await importVideo("small", width: 160, height: 120, seconds: 1, red: 0, green: 200, blue: 0, into: &project)
        for media in [wide, tall, small] {
            try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        }
        let url = try await export(project, resolution: .p720)
        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 720)
        XCTAssertEqual(info.height, 720)
        XCTAssertEqual(info.durationSeconds, 3, accuracy: 0.15)
    }

    func testAVideoFileCutOffHalfWayIsRefused() async throws {
        let project = try store.create(name: "Broken file", canvas: .landscape16x9, frameRate: 30)
        let whole = root.appendingPathComponent("whole.mov")
        try await FixtureVideo.make(at: whole, width: 640, height: 360, seconds: 2, red: 10, green: 10, blue: 10)
        let data = try Data(contentsOf: whole)
        let broken = root.appendingPathComponent("broken.mov")
        try data.prefix(data.count / 2).write(to: broken)

        do {
            _ = try await MediaImporter.importVideo(
                at: broken, originalName: "broken.mov", into: store.mediaDirectory(for: project.id)
            )
            XCTFail("half a video file should not be accepted")
        } catch {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: store.mediaDirectory(for: project.id).path)) ?? []
        XCTAssertTrue(leftovers.isEmpty, "a refused file should not stay in the project: \(leftovers)")
    }

    func testOneUnreadableProjectDoesNotHideTheOthers() throws {
        let good = try store.create(name: "Good", canvas: .portrait9x16, frameRate: 30)
        let bad = try store.create(name: "Bad", canvas: .portrait9x16, frameRate: 30)
        try Data("{ \"formatVersion\": 4, \"name\": ".utf8)
            .write(to: store.directory(for: bad.id).appendingPathComponent("project.json"))
        // A folder that is not a project at all.
        try FileManager.default.createDirectory(
            at: store.rootURL.appendingPathComponent("not-a-project", isDirectory: true),
            withIntermediateDirectories: true
        )

        let reopened = ProjectStore(rootURL: store.rootURL)
        XCTAssertEqual(reopened.summaries.map(\.id), [good.id])
        XCTAssertEqual(reopened.unreadableCount, 1)
        XCTAssertNoThrow(try reopened.load(id: good.id))
    }

    func testAThousandEditsCanBeUndoneAndRedone() {
        var history = EditHistory()
        var timeline = Timeline()
        let mediaID = UUID()
        let began = Date()
        for index in 0..<1_000 {
            history.record(timeline)
            timeline.clips.append(Clip(
                mediaID: mediaID, sourceStart: MediaTime(seconds: Double(index)), duration: MediaTime(seconds: 1)
            ))
        }
        let final = timeline
        var undone = 0
        while let previous = history.undo(current: timeline) {
            timeline = previous
            undone += 1
        }
        // Only the most recent hundred are kept.
        XCTAssertEqual(undone, history.limit)
        XCTAssertEqual(timeline.clips.count, 1_000 - history.limit)
        var redone = 0
        while let next = history.redo(current: timeline) {
            timeline = next
            redone += 1
        }
        XCTAssertEqual(redone, history.limit)
        XCTAssertEqual(timeline, final)
        report("1000 edits recorded, 100 undone, 100 redone", Date().timeIntervalSince(began), "seconds")
    }

    // MARK: Speed

    func testALargeProjectSavesAndOpensQuickly() throws {
        var project = try store.create(name: "Large", canvas: .landscape16x9, frameRate: 30)
        let media = MediaItem(
            id: UUID(), fileName: "a.mov", originalName: "A",
            duration: MediaTime(seconds: 600), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
        )
        project.media = [media]
        for index in 0..<500 {
            var clip = Clip(
                mediaID: media.id, sourceStart: MediaTime(seconds: Double(index)), duration: MediaTime(seconds: 1)
            )
            clip.look.saturation = 1.2
            try TimelineEditor.append(clip, to: &project.timeline)
        }
        for index in 0..<200 {
            _ = try TimelineEditor.addOverlay(
                .text(TextStyle(text: "Caption \(index)")), at: MediaTime(seconds: Double(index) * 2),
                size: 0.05, in: &project.timeline
            )
        }

        var began = Date()
        try store.save(project)
        let saveSeconds = Date().timeIntervalSince(began)
        began = Date()
        let loaded = try store.load(id: project.id)
        let loadSeconds = Date().timeIntervalSince(began)

        XCTAssertEqual(loaded.timeline, project.timeline)
        report("save a project with 500 clips and 200 titles", saveSeconds, "seconds")
        report("open a project with 500 clips and 200 titles", loadSeconds, "seconds")
        // Saving happens after every edit, so it must stay well under a blink.
        XCTAssertLessThan(saveSeconds, 1)
        XCTAssertLessThan(loadSeconds, 1)
    }

    func testAPreviewOfSixtyClipsIsAssembledQuickly() async throws {
        var project = try store.create(name: "Sixty", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo("grey", seconds: 2, red: 90, green: 90, blue: 90, into: &project)
        for index in 0..<60 {
            var clip = Clip(mediaID: media.id, sourceStart: .zero, duration: MediaTime(seconds: 1))
            if index > 0, index % 2 == 0 {
                clip.transitionIn = ClipTransition(kind: .crossfade, duration: MediaTime(seconds: 0.3))
            }
            try TimelineEditor.append(clip, to: &project.timeline)
        }
        let began = Date()
        let built = try await CompositionBuilder.build(
            project: project,
            mediaDirectory: store.mediaDirectory(for: project.id),
            renderSize: project.canvas.renderSize(shortSide: 1080),
            frameRate: 30
        )
        let seconds = Date().timeIntervalSince(began)
        report("assemble the preview of 60 clips with 29 transitions", seconds, "seconds")
        XCTAssertEqual(built.duration.seconds, project.timeline.duration.seconds, accuracy: 0.05)
        // This runs after every edit that changes the clip structure.
        XCTAssertLessThan(seconds, 10)
    }

    func testExportWithEverythingSwitchedOn() async throws {
        var project = try store.create(name: "Everything", canvas: .landscape16x9, frameRate: 30)
        let first = try await importVideo("blue", seconds: 3, red: 20, green: 60, blue: 200, into: &project)
        let second = try await importVideo("orange", seconds: 3, red: 230, green: 120, blue: 30, into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: first), to: &project.timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: second), to: &project.timeline)

        var one = project.timeline.clips[0]
        one.look.saturation = 1.4
        one.look.contrast = 1.2
        one.motion = ClipMotion(endZoom: 1.3, endOffsetX: 0.05, endOffsetY: 0)
        try TimelineEditor.updateClip(one, in: &project.timeline)
        var two = project.timeline.clips[1]
        two.transitionIn = ClipTransition(kind: .crossfade, duration: ClipTransition.defaultDuration)
        two.look.temperature = 0.3
        try TimelineEditor.updateClip(two, in: &project.timeline)

        let titleID = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "नमस्कार, मी निर्वैश")), at: .zero, size: 0.08, in: &project.timeline
        )
        try TimelineEditor.setKeyframe(
            overlayID: titleID, at: .zero,
            state: OverlayState(centerX: 0.3, centerY: 0.8, size: 0.06, rotationDegrees: 0, opacity: 1),
            in: &project.timeline
        )
        try TimelineEditor.setKeyframe(
            overlayID: titleID, at: MediaTime(seconds: 2.5),
            state: OverlayState(centerX: 0.7, centerY: 0.8, size: 0.1, rotationDegrees: 10, opacity: 1),
            in: &project.timeline
        )
        let length = project.timeline.duration.seconds
        XCTAssertEqual(length, 5.5, accuracy: 0.001)

        let began = Date()
        let url = try await export(project, resolution: .p1080)
        SampleExports.keep(url, as: "05-everything-on-1080p")
        let seconds = Date().timeIntervalSince(began)
        report("export 5.5 s at 1080p with looks, slow move, transition, animated title", seconds, "seconds")
        report("the same export, time taken per second of video", seconds / length, "ratio")

        let info = try await ExportService.inspect(url)
        XCTAssertEqual(info.width, 1920)
        XCTAssertEqual(info.height, 1080)
        XCTAssertEqual(info.durationSeconds, length, accuracy: 0.2)
        report("the same export, file size", Double(info.fileSizeBytes) / 1_048_576, "megabytes")
    }

    func testTimelinePicturesAreMadeQuicklyAndReused() async throws {
        var project = try store.create(name: "Thumbs", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo("teal", width: 1280, height: 720, seconds: 4, red: 0, green: 150, blue: 150, into: &project)
        let url = store.mediaDirectory(for: project.id).appendingPathComponent(media.fileName)
        let provider = ThumbnailProvider()

        var began = Date()
        for index in 0..<16 {
            let image = await provider.image(for: url, atSeconds: Double(index) * 0.25)
            XCTAssertNotNil(image, "no picture for \(Double(index) * 0.25) s")
        }
        let first = Date().timeIntervalSince(began)
        began = Date()
        for index in 0..<16 {
            _ = await provider.image(for: url, atSeconds: Double(index) * 0.25)
        }
        let again = Date().timeIntervalSince(began)
        report("16 timeline pictures from a 720p clip, first time", first, "seconds")
        report("the same 16 pictures again, from the cache", again, "seconds")
        XCTAssertLessThan(again, first, "the second pass should come from the cache")
        let image = await provider.image(for: url, atSeconds: 1)
        XCTAssertLessThanOrEqual(max(image?.size.width ?? 0, image?.size.height ?? 0), 160)
    }
}
