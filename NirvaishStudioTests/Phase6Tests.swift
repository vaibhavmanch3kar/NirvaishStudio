import AVFoundation
import CoreGraphics
import XCTest
@testable import NirvaishStudio

// Speed ramps, still frames, clips played backwards and videos on top.

private func video(_ seconds: Double, name: String = "clip", hasAudio: Bool = false) -> MediaItem {
    MediaItem(
        id: UUID(), fileName: "\(name).mov", originalName: name, duration: MediaTime(seconds: seconds),
        pixelWidth: 640, pixelHeight: 360, hasAudio: hasAudio, kind: .video
    )
}

private func makeTimeline(of media: MediaItem...) throws -> Timeline {
    var timeline = Timeline()
    for item in media {
        try TimelineEditor.append(TimelineEditor.makeClip(for: item), to: &timeline)
    }
    return timeline
}

// MARK: Speed ramps

final class SpeedRampTests: XCTestCase {
    func testSharesOfTimeAddUpToOne() {
        for preset in SpeedRamp.Preset.allCases {
            let shares = preset.ramp.timeShares
            XCTAssertEqual(shares.count, SpeedRamp.segmentCount)
            XCTAssertEqual(shares.reduce(0, +), 1, accuracy: 0.000_001, preset.title)
            XCTAssertTrue(shares.allSatisfy { $0 > 0 })
        }
    }

    func testOneSpeedEverywhereIsThatSpeed() {
        let ramp = SpeedRamp(points: [2, 2, 2, 2, 2])
        XCTAssertEqual(ramp.averageSpeed, 2, accuracy: 0.000_001)
        XCTAssertEqual(ramp.sourceFraction(atTimeFraction: 0.25), 0.25, accuracy: 0.000_001)
        XCTAssertEqual(ramp.sourceFraction(atTimeFraction: 0.8), 0.8, accuracy: 0.000_001)
    }

    func testSlowPartsTakeMoreOfTheTime() {
        let ramp = SpeedRamp.Preset.speedUp.ramp
        // It starts slowly, so half-way through its time it has shown less
        // than half of the source.
        XCTAssertLessThan(ramp.sourceFraction(atTimeFraction: 0.5), 0.4)
        XCTAssertEqual(ramp.sourceFraction(atTimeFraction: 0), 0, accuracy: 0.000_001)
        XCTAssertEqual(ramp.sourceFraction(atTimeFraction: 1), 1, accuracy: 0.000_001)
        var last = -1.0
        for step in 0...50 {
            let now = ramp.sourceFraction(atTimeFraction: Double(step) / 50)
            XCTAssertGreaterThanOrEqual(now, last)
            last = now
        }
        // The same shape both ways round is half-way at half time.
        XCTAssertEqual(SpeedRamp.Preset.slowMiddle.ramp.sourceFraction(atTimeFraction: 0.5), 0.5, accuracy: 0.001)
    }

    func testSpeedsOutsideTheRangeAreBroughtIn() {
        let ramp = SpeedRamp(points: [0, 100, .nan]).clamped()
        XCTAssertEqual(ramp.points, [Clip.speedRange.lowerBound, Clip.speedRange.upperBound, 1])
        XCTAssertEqual(SpeedRamp(points: [9]).clamped().points.count, SpeedRamp.pointCount)
        XCTAssertEqual(SpeedRamp(points: []).clamped().points, Array(repeating: 1, count: SpeedRamp.pointCount))
    }

    func testSettingARampChangesTheLengthAndKeepsTheSource() throws {
        var timeline = try makeTimeline(of: video(4))
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeedRamp(clipID: id, ramp: SpeedRamp(points: [2, 2, 2, 2, 2]), in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].sourceDuration.seconds, 4, accuracy: 0.001)

        let ramp = SpeedRamp.Preset.slowMiddle.ramp
        try TimelineEditor.setSpeedRamp(clipID: id, ramp: ramp, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 4 / ramp.averageSpeed, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].sourceDuration.seconds, 4, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].speedRamp, ramp)

        // Taking it off leaves the clip as long as it was, at one speed.
        let length = timeline.clips[0].duration
        try TimelineEditor.setSpeedRamp(clipID: id, ramp: nil, in: &timeline)
        XCTAssertNil(timeline.clips[0].speedRamp)
        XCTAssertEqual(timeline.clips[0].duration, length)
    }

    func testEditingTheClipAppliesAndRemovesARamp() throws {
        var timeline = try makeTimeline(of: video(4))
        var draft = timeline.clips[0]
        draft.speedRamp = SpeedRamp.Preset.fastMiddle.ramp
        try TimelineEditor.updateClip(draft, in: &timeline)
        XCTAssertNotNil(timeline.clips[0].speedRamp)
        XCTAssertNotEqual(timeline.clips[0].duration.seconds, 4, accuracy: 0.05)

        draft = timeline.clips[0]
        draft.speedRamp = nil
        draft.speed = 1
        try TimelineEditor.updateClip(draft, in: &timeline)
        XCTAssertNil(timeline.clips[0].speedRamp)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 4, accuracy: 0.01)
    }

    func testSplittingARampedClipKeepsAllOfTheSource() throws {
        var timeline = try makeTimeline(of: video(4))
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeedRamp(clipID: id, ramp: SpeedRamp.Preset.speedUp.ramp, in: &timeline)
        let whole = timeline.clips[0]
        let cut = MediaTime(seconds: whole.duration.seconds / 2)
        _ = try TimelineEditor.split(at: cut, in: &timeline)
        XCTAssertEqual(timeline.clips.count, 2)
        let first = timeline.clips[0]
        let second = timeline.clips[1]
        XCTAssertEqual(first.duration.seconds + second.duration.seconds, whole.duration.seconds, accuracy: 0.001)
        XCTAssertEqual(first.sourceDuration.seconds + second.sourceDuration.seconds, 4, accuracy: 0.01)
        XCTAssertEqual(second.sourceStart.seconds, first.sourceDuration.seconds, accuracy: 0.01)
        // The first half is the slow half.
        XCTAssertLessThan(first.speed, second.speed)
    }

    func testACutClipPlaysEveryMomentWhenItDidBefore() throws {
        for preset in SpeedRamp.Preset.allCases {
            var timeline = try makeTimeline(of: video(10))
            try TimelineEditor.setSpeedRamp(clipID: timeline.clips[0].id, ramp: preset.ramp, in: &timeline)
            let whole = timeline.clips[0]
            let cut = MediaTime(seconds: whole.duration.seconds * 0.43)
            _ = try TimelineEditor.split(at: cut, in: &timeline)
            let halves = timeline.clips
            // Each moment of the source, before and after the cut.
            for step in 1..<40 {
                let source = MediaTime(seconds: 10 * Double(step) / 40)
                let before = whole.timelineOffset(atSourceOffset: source).seconds
                let after: Double
                if source < halves[1].sourceStart {
                    after = halves[0].timelineOffset(atSourceOffset: source).seconds
                } else {
                    after = halves[0].duration.seconds
                        + halves[1].timelineOffset(atSourceOffset: source - halves[1].sourceStart).seconds
                }
                XCTAssertEqual(after, before, accuracy: 0.04, "\(preset.title), \(source.seconds) s into the file")
            }
        }
    }

    func testTimeAndSourceFractionsAreOpposites() {
        for preset in SpeedRamp.Preset.allCases {
            for step in 0...20 {
                let time = Double(step) / 20
                let source = preset.ramp.sourceFraction(atTimeFraction: time)
                XCTAssertEqual(preset.ramp.timeFraction(atSourceFraction: source), time, accuracy: 0.000_001)
            }
        }
    }

    func testAMapPutsEachPieceWhereItsShareSays() {
        let range = CMTimeRange(
            start: CMTime(seconds: 1, preferredTimescale: 600), duration: CMTime(seconds: 4, preferredTimescale: 600)
        )
        let map = CompositionBuilder.TimeMap(
            range: range, start: CMTime(seconds: 10, preferredTimescale: 600),
            duration: CMTime(seconds: 8, preferredTimescale: 600), shares: [0.75, 0.25]
        )
        // The first half of the source takes three quarters of the time.
        XCTAssertEqual(map.timelineTime(for: CMTime(seconds: 1, preferredTimescale: 600)).seconds, 10, accuracy: 0.001)
        XCTAssertEqual(map.timelineTime(for: CMTime(seconds: 3, preferredTimescale: 600)).seconds, 16, accuracy: 0.001)
        XCTAssertEqual(map.timelineTime(for: CMTime(seconds: 2, preferredTimescale: 600)).seconds, 13, accuracy: 0.001)
        XCTAssertEqual(map.timelineTime(for: CMTime(seconds: 5, preferredTimescale: 600)).seconds, 18, accuracy: 0.001)
        XCTAssertEqual(map.timelineTime(for: CMTime(seconds: 4, preferredTimescale: 600)).seconds, 17, accuracy: 0.001)
    }
}

// MARK: Still frames

final class FreezeFrameTests: XCTestCase {
    func testHoldingAFrameInTheMiddleCutsTheClipAroundIt() throws {
        var timeline = try makeTimeline(of: video(4))
        let still = try TimelineEditor.freezeFrame(at: MediaTime(seconds: 1.5), in: &timeline)
        XCTAssertEqual(timeline.clips.count, 3)
        XCTAssertEqual(timeline.clips[1].id, still)
        XCTAssertTrue(timeline.clips[1].isFreezeFrame)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 1.5, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].sourceStart.seconds, 1.5, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].sourceDuration, .zero)
        XCTAssertEqual(timeline.clips[2].sourceStart.seconds, 1.5, accuracy: 0.001)
        XCTAssertEqual(timeline.duration.seconds, 6, accuracy: 0.001)
    }

    func testHoldingTheFirstFrameDoesNotCutTheClip() throws {
        var timeline = try makeTimeline(of: video(4))
        let still = try TimelineEditor.freezeFrame(at: .zero, in: &timeline)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].id, still)
        XCTAssertFalse(timeline.clips[1].isFreezeFrame)
        XCTAssertEqual(timeline.duration.seconds, 6, accuracy: 0.001)
    }

    func testAStillOfASpedUpClipHoldsTheRightFrame() throws {
        var timeline = try makeTimeline(of: video(4))
        try TimelineEditor.setSpeed(clipID: timeline.clips[0].id, speed: 2, in: &timeline)
        // One second in at double speed is two seconds into the file.
        try TimelineEditor.freezeFrame(at: MediaTime(seconds: 1), in: &timeline)
        XCTAssertEqual(timeline.clips[1].sourceStart.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].speed, 1)
    }

    func testAStillCanBeMadeLongerThanItsFile() throws {
        let media = video(4)
        var timeline = try makeTimeline(of: media)
        let still = try TimelineEditor.freezeFrame(at: MediaTime(seconds: 3.5), in: &timeline)
        try TimelineEditor.trimTrailing(
            clipID: still, by: MediaTime(seconds: 5), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(timeline.clips[1].duration.seconds, 7, accuracy: 0.001)
        try TimelineEditor.trimTrailing(
            clipID: still, by: MediaTime(seconds: 100), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(timeline.clips[1].duration, Clip.longestFreeze)
        try TimelineEditor.trimLeading(clipID: still, by: MediaTime(seconds: 20), in: &timeline)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 10, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[1].sourceStart.seconds, 3.5, accuracy: 0.001, "the held frame must not change")

        // Checking the project against its files leaves the still alone.
        XCTAssertEqual(TimelineEditor.sanitize(&timeline, media: [media]), 0)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 10, accuracy: 0.001)
    }

    func testAStillHasNoSpeedOrSoundTools() throws {
        let media = video(4, hasAudio: true)
        var timeline = try makeTimeline(of: media)
        let still = try TimelineEditor.freezeFrame(at: MediaTime(seconds: 1), in: &timeline)
        try TimelineEditor.setSpeed(clipID: still, speed: 2, in: &timeline)
        XCTAssertEqual(timeline.clips[1].duration.seconds, 2, accuracy: 0.001)
        XCTAssertThrowsError(try TimelineEditor.setSpeedRamp(
            clipID: still, ramp: SpeedRamp.Preset.speedUp.ramp, in: &timeline
        ))
    }
}

// MARK: Backwards

final class ReverseRuleTests: XCTestCase {
    func testTurningAClipRoundAndBack() throws {
        let media = video(6)
        var timeline = try makeTimeline(of: media)
        let id = timeline.clips[0].id
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: 1), in: &timeline)
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: -3), mediaDuration: media.duration, in: &timeline)
        let before = timeline.clips[0]
        XCTAssertEqual(before.sourceStart.seconds, 1, accuracy: 0.001)
        XCTAssertEqual(before.duration.seconds, 2, accuracy: 0.001)

        let backwards = video(2, name: "backwards")
        try TimelineEditor.applyReverse(clipID: id, reversed: backwards, in: &timeline)
        XCTAssertTrue(timeline.clips[0].isReversed)
        XCTAssertEqual(timeline.clips[0].mediaID, backwards.id)
        XCTAssertEqual(timeline.clips[0].sourceStart, .zero)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 2, accuracy: 0.001)

        try TimelineEditor.undoReverse(clipID: id, in: &timeline)
        XCTAssertEqual(timeline.clips[0], before)
    }

    func testTurningBackAfterATrimShowsTheMatchingPart() throws {
        let media = video(6)
        var timeline = try makeTimeline(of: media)
        let id = timeline.clips[0].id
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: 1), in: &timeline)
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: -3), mediaDuration: media.duration, in: &timeline)
        let backwards = video(2, name: "backwards")
        try TimelineEditor.applyReverse(clipID: id, reversed: backwards, in: &timeline)

        // Half a second off the end of the backwards clip is half a second
        // off the start of the original.
        try TimelineEditor.trimTrailing(
            clipID: id, by: MediaTime(seconds: -0.5), mediaDuration: backwards.duration, in: &timeline
        )
        try TimelineEditor.undoReverse(clipID: id, in: &timeline)
        XCTAssertEqual(timeline.clips[0].mediaID, media.id)
        XCTAssertEqual(timeline.clips[0].sourceStart.seconds, 1.5, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 1.5, accuracy: 0.001)
        XCTAssertFalse(timeline.clips[0].isReversed)
    }

    func testACopyAFrameShortShortensTheClip() throws {
        var timeline = try makeTimeline(of: video(2))
        let id = timeline.clips[0].id
        try TimelineEditor.applyReverse(clipID: id, reversed: video(1.96, name: "backwards"), in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 1.96, accuracy: 0.001)
    }

    func testAMissingOriginalIsForgotten() throws {
        let media = video(2)
        var timeline = try makeTimeline(of: media)
        let backwards = video(2, name: "backwards")
        try TimelineEditor.applyReverse(clipID: timeline.clips[0].id, reversed: backwards, in: &timeline)
        XCTAssertEqual(TimelineEditor.sanitize(&timeline, media: [backwards]), 0)
        XCTAssertEqual(timeline.clips.count, 1)
        XCTAssertFalse(timeline.clips[0].isReversed)
    }
}

// MARK: Cutting to the playhead

final class CutToPlayheadTests: XCTestCase {
    func testRemovingWhatComesBeforeKeepsTheRest() throws {
        var timeline = try makeTimeline(of: video(10))
        try TimelineEditor.append(TimelineEditor.makeClip(for: video(4, name: "second.mov")), to: &timeline)
        let kept = try TimelineEditor.removePart(.before, of: MediaTime(seconds: 3), in: &timeline)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].id, kept)
        XCTAssertEqual(timeline.clips[0].sourceStart.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 7, accuracy: 0.001)
        XCTAssertEqual(timeline.duration.seconds, 11, accuracy: 0.001)
    }

    func testRemovingWhatComesAfterKeepsTheStart() throws {
        var timeline = try makeTimeline(of: video(10))
        try TimelineEditor.append(TimelineEditor.makeClip(for: video(4, name: "second.mov")), to: &timeline)
        let kept = try TimelineEditor.removePart(.after, of: MediaTime(seconds: 3), in: &timeline)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].id, kept)
        XCTAssertEqual(timeline.clips[0].sourceStart.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 3, accuracy: 0.001)
        // The second clip moved up to close the gap.
        XCTAssertEqual(timeline.startTime(ofClipAt: 1).seconds, 3, accuracy: 0.001)
    }

    func testACutTooNearTheEdgeChangesNothing() throws {
        var timeline = try makeTimeline(of: video(10))
        let before = timeline
        XCTAssertThrowsError(try TimelineEditor.removePart(.before, of: .zero, in: &timeline))
        XCTAssertEqual(timeline, before)
    }
}

// MARK: Video on top

final class VideoOverlayRuleTests: XCTestCase {
    func testAVideoOnTopIsAsLongAsItsFileOrTheRestOfTheVideo() throws {
        var timeline = try makeTimeline(of: video(10))
        let short = video(3, name: "top")
        let first = try TimelineEditor.addVideoOverlay(media: short, at: MediaTime(seconds: 2), in: &timeline)
        let overlay = try XCTUnwrap(timeline.overlays.first { $0.id == first })
        XCTAssertTrue(overlay.isVideo)
        XCTAssertEqual(overlay.videoMediaID, short.id)
        XCTAssertEqual(overlay.duration.seconds, 3, accuracy: 0.001)

        let second = try TimelineEditor.addVideoOverlay(media: video(30, name: "long"), at: MediaTime(seconds: 4), in: &timeline)
        let late = try XCTUnwrap(timeline.overlays.first { $0.id == second })
        XCTAssertEqual(late.duration.seconds, 6, accuracy: 0.001)
        XCTAssertNotEqual(late.lane, overlay.lane, "two that overlap need a row each")
    }

    func testTrimmingAVideoOnTopStaysInsideItsFile() throws {
        var timeline = try makeTimeline(of: video(10))
        let media = video(3, name: "top")
        let id = try TimelineEditor.addVideoOverlay(media: media, at: MediaTime(seconds: 2), in: &timeline)
        func overlay() throws -> Overlay { try XCTUnwrap(timeline.overlays.first { $0.id == id }) }

        // Its start cannot be pulled earlier than the start of the file.
        try TimelineEditor.trimOverlay(
            id: id, edge: .leading, by: MediaTime(seconds: -1), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(try overlay().start.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(try overlay().sourceStart, .zero)

        try TimelineEditor.trimOverlay(
            id: id, edge: .leading, by: MediaTime(seconds: 1), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(try overlay().start.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(try overlay().sourceStart.seconds, 1, accuracy: 0.001)
        XCTAssertEqual(try overlay().duration.seconds, 2, accuracy: 0.001)

        // Nor its end past the end of the file.
        try TimelineEditor.trimOverlay(
            id: id, edge: .trailing, by: MediaTime(seconds: 5), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(try overlay().duration.seconds, 2, accuracy: 0.001)

        try TimelineEditor.trimOverlay(
            id: id, edge: .leading, by: MediaTime(seconds: -0.5), mediaDuration: media.duration, in: &timeline
        )
        XCTAssertEqual(try overlay().sourceStart.seconds, 0.5, accuracy: 0.001)
        XCTAssertEqual(try overlay().duration.seconds, 2.5, accuracy: 0.001)
    }

    func testEditingAVideoOnTopKeepsItsPlaceInTheFile() throws {
        var timeline = try makeTimeline(of: video(10))
        let media = video(3, name: "top")
        let id = try TimelineEditor.addVideoOverlay(media: media, at: .zero, in: &timeline)
        try TimelineEditor.trimOverlay(
            id: id, edge: .leading, by: MediaTime(seconds: 1), mediaDuration: media.duration, in: &timeline
        )
        var draft = try XCTUnwrap(timeline.overlays.first { $0.id == id })
        draft.volume = 9
        draft.isMuted = true
        draft.sourceStart = .zero
        try TimelineEditor.updateOverlay(draft, in: &timeline)
        let saved = try XCTUnwrap(timeline.overlays.first { $0.id == id })
        XCTAssertEqual(saved.volume, 2)
        XCTAssertTrue(saved.isMuted)
        XCTAssertEqual(saved.sourceStart.seconds, 1, accuracy: 0.001)
    }

    func testAVideoOnTopWithoutItsFileIsDropped() throws {
        let main = video(10)
        var timeline = try makeTimeline(of: main)
        let top = video(3, name: "top")
        try TimelineEditor.addVideoOverlay(media: top, at: .zero, in: &timeline)
        _ = TimelineEditor.sanitize(&timeline, media: [main, top])
        XCTAssertEqual(timeline.overlays.count, 1)
        _ = TimelineEditor.sanitize(&timeline, media: [main])
        XCTAssertTrue(timeline.overlays.isEmpty)
    }
}

// MARK: Saved projects

final class FormatFiveTests: XCTestCase {
    func testAProjectSavedBeforeTheseFeaturesStillOpens() throws {
        let main = video(4)
        var project = Project(name: "Old", canvas: .landscape16x9, frameRate: 30)
        project.media = [main]
        project.timeline = try makeTimeline(of: main)
        _ = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Hello")), at: .zero, size: Overlay.defaultTextSize, in: &project.timeline
        )

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(project)) as? [String: Any])
        json["formatVersion"] = 4
        var saved = try XCTUnwrap(json["timeline"] as? [String: Any])
        var tracks = try XCTUnwrap(saved["tracks"] as? [[String: Any]])
        var clips = try XCTUnwrap(tracks[0]["clips"] as? [[String: Any]])
        XCTAssertNotNil(clips[0].removeValue(forKey: "isFreezeFrame"))
        clips[0].removeValue(forKey: "speedRamp")
        clips[0].removeValue(forKey: "reversedFrom")
        tracks[0]["clips"] = clips
        saved["tracks"] = tracks
        var overlays = try XCTUnwrap(saved["overlays"] as? [[String: Any]])
        XCTAssertNotNil(overlays[0].removeValue(forKey: "sourceStart"))
        XCTAssertNotNil(overlays[0].removeValue(forKey: "volume"))
        XCTAssertNotNil(overlays[0].removeValue(forKey: "isMuted"))
        saved["overlays"] = overlays
        json["timeline"] = saved

        let loaded = try JSONDecoder().decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertFalse(loaded.timeline.clips[0].isFreezeFrame)
        XCTAssertNil(loaded.timeline.clips[0].speedRamp)
        XCTAssertNil(loaded.timeline.clips[0].reversedFrom)
        XCTAssertEqual(loaded.timeline.overlays[0].volume, 1)
        XCTAssertFalse(loaded.timeline.overlays[0].isMuted)
        XCTAssertEqual(loaded.timeline.overlays[0].sourceStart, .zero)
    }

    func testTheNewSettingsAreSavedAndReadBack() throws {
        let main = video(4)
        let top = video(2, name: "top")
        var project = Project(name: "New", canvas: .landscape16x9, frameRate: 30)
        project.media = [main, top]
        project.timeline = try makeTimeline(of: main)
        let id = project.timeline.clips[0].id
        try TimelineEditor.setSpeedRamp(clipID: id, ramp: SpeedRamp.Preset.slowMiddle.ramp, in: &project.timeline)
        try TimelineEditor.freezeFrame(at: MediaTime(seconds: 1), in: &project.timeline)
        try TimelineEditor.applyReverse(clipID: id, reversed: video(1, name: "backwards"), in: &project.timeline)
        try TimelineEditor.addVideoOverlay(media: top, at: .zero, in: &project.timeline)

        let loaded = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        XCTAssertEqual(loaded.timeline, project.timeline)
        XCTAssertEqual(Project.currentFormatVersion, 5)
    }
}

// MARK: Exported files

/// Exports real files and reads their pixels and sound back. Runs only on a
/// Mac or macOS build machine.
@MainActor
final class Phase6ExportTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("phase6-export-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    // MARK: Helpers

    private typealias RGB = (red: Int, green: Int, blue: Int)

    private func color(of url: URL, atSeconds seconds: Double, x: Double = 0.5, y: Double = 0.5) async throws -> RGB {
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

    private nonisolated func isRed(_ color: RGB) -> Bool {
        color.red > color.green + 80 && color.red > color.blue + 80
    }

    private nonisolated func isBlue(_ color: RGB) -> Bool {
        color.blue > color.red + 80 && color.blue > color.green + 80
    }

    private nonisolated func isWhite(_ color: RGB) -> Bool {
        color.red > 190 && color.green > 190 && color.blue > 190
    }

    private func expect(
        _ test: (RGB) -> Bool, _ name: String, in url: URL, at seconds: Double, x: Double = 0.5, y: Double = 0.5,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let found = try await color(of: url, atSeconds: seconds, x: x, y: y)
        XCTAssertTrue(test(found), "expected \(name) at \(seconds) s, got \(found)", file: file, line: line)
    }

    private func expectLength(
        of url: URL, _ expected: Double, accuracy: Double, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let found = try await seconds(of: url)
        XCTAssertEqual(found, expected, accuracy: accuracy, file: file, line: line)
    }

    private func seconds(of url: URL) async throws -> Double {
        try await AVURLAsset(url: url).load(.duration).seconds
    }

    /// A 16-bit mono WAV file: a tone for the first `toneSeconds`, then
    /// silence up to `seconds`.
    private func makeTone(seconds: Double, toneSeconds: Double) throws -> URL {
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
            let time = Double(index) / Double(rate)
            let value = time < toneSeconds ? sin(2 * Double.pi * 440 * time) * 0.5 : 0
            append16(UInt16(bitPattern: Int16(value * 32_767)))
        }
        let url = root.appendingPathComponent("tone-\(UUID().uuidString).wav")
        try data.write(to: url)
        return url
    }

    /// A two-second video, red for its first second and blue for its second.
    /// With `withSound`, a tone plays during the red second only: the video
    /// and the tone are put together by the app's own export.
    private func makeRedThenBlue(withSound: Bool = false) async throws -> URL {
        let silent = root.appendingPathComponent("red-then-blue-\(UUID().uuidString).mov")
        try await FixtureVideo.make(
            at: silent, width: 640, height: 360, seconds: 2, red: 255, green: 0, blue: 0,
            secondHalf: (red: 0, green: 0, blue: 255)
        )
        guard withSound else { return silent }

        var project = try store.create(name: "Fixture", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo(at: silent, named: "two", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        let tone = try await MediaImporter.importAudio(
            at: try makeTone(seconds: 2, toneSeconds: 1), originalName: "tone.wav",
            into: store.mediaDirectory(for: project.id)
        )
        project.media.append(tone)
        _ = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)
        let exported = try await export(project)
        let kept = root.appendingPathComponent("red-then-blue-sound-\(UUID().uuidString).mp4")
        try FileManager.default.copyItem(at: exported, to: kept)
        return kept
    }

    private func importVideo(at url: URL, named name: String, into project: inout Project) async throws -> MediaItem {
        let media = try await MediaImporter.importVideo(
            at: url, originalName: name, into: store.mediaDirectory(for: project.id)
        )
        project.media.append(media)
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

    private func loudness(of url: URL, from start: Double, to end: Double) async throws -> Double {
        let envelope = try await AudioAnalyzer.envelope(
            of: url, from: MediaTime(seconds: start), duration: MediaTime(seconds: end - start), windowSeconds: 0.05
        )
        guard !envelope.isEmpty else { return 0 }
        return Double(envelope.reduce(0, +)) / Double(envelope.count)
    }

    // MARK: Tests

    func testTheFixtureIsRedThenBlue() async throws {
        let url = try await makeRedThenBlue()
        try await expectLength(of: url, 2, accuracy: 0.1)
        try await expect(isRed, "red", in: url, at: 0.4)
        try await expect(isBlue, "blue", in: url, at: 1.6)
    }

    func testAStillHoldsItsFrameInTheExport() async throws {
        var project = try store.create(name: "Still", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo(at: try await makeRedThenBlue(), named: "two", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        // Hold a red frame for two seconds, half a second in.
        try TimelineEditor.freezeFrame(at: MediaTime(seconds: 0.5), in: &project.timeline)
        XCTAssertEqual(project.timeline.duration.seconds, 4, accuracy: 0.05)

        let url = try await export(project)
        SampleExports.keep(url, as: "06-still-frame-720p")
        try await expectLength(of: url, 4, accuracy: 0.15)
        try await expect(isRed, "red", in: url, at: 0.25)
        // Had the video simply played on, it would be blue from 1 s.
        let early = try await color(of: url, atSeconds: 1.2)
        let late = try await color(of: url, atSeconds: 2.3)
        XCTAssertTrue(isRed(early), "the still should be red at 1.2 s, got \(early)")
        XCTAssertTrue(isRed(late), "the still should be red at 2.3 s, got \(late)")
        // After the still the clip carries on: red to 3 s, then blue.
        try await expect(isRed, "red", in: url, at: 2.75)
        let after = try await color(of: url, atSeconds: 3.6)
        XCTAssertTrue(isBlue(after), "the rest of the clip should play after the still, got \(after)")
    }

    func testASpeedRampMovesTheChangeOfColour() async throws {
        var project = try store.create(name: "Ramp", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo(at: try await makeRedThenBlue(), named: "two", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        let ramp = SpeedRamp.Preset.speedUp.ramp
        try TimelineEditor.setSpeedRamp(clipID: project.timeline.clips[0].id, ramp: ramp, in: &project.timeline)
        let length = project.timeline.duration.seconds

        // Where the middle of the file (red turning blue) lands on the
        // timeline: later than half-way, because the clip starts slowly.
        var change = 0.0
        for step in 0...1000 where ramp.sourceFraction(atTimeFraction: Double(step) / 1000) < 0.5 {
            change = Double(step) / 1000 * length
        }
        XCTAssertGreaterThan(change, length / 2 + 0.2)

        let url = try await export(project)
        SampleExports.keep(url, as: "07-speed-ramp-720p")
        try await expectLength(of: url, length, accuracy: 0.15)
        // At one speed this moment would already be blue.
        let before = try await color(of: url, atSeconds: change - 0.15)
        let after = try await color(of: url, atSeconds: change + 0.15)
        XCTAssertGreaterThan(change - 0.15, length / 2)
        XCTAssertTrue(isRed(before), "still red at \(change - 0.15) s, got \(before)")
        XCTAssertTrue(isBlue(after), "blue by \(change + 0.15) s, got \(after)")
    }

    func testABackwardsCopyHasItsPictureAndSoundTurnedRound() async throws {
        let source = try await makeRedThenBlue(withSound: true)
        let toneBefore = try await loudness(of: source, from: 0.2, to: 0.8)
        let silenceBefore = try await loudness(of: source, from: 1.2, to: 1.8)
        XCTAssertGreaterThan(toneBefore, 0.1, "the fixture should have a tone")
        XCTAssertLessThan(silenceBefore, 0.02)

        let output = root.appendingPathComponent("backwards.mov")
        let box = ProgressBox()
        try await VideoReverser.reverse(
            sourceURL: source,
            range: CMTimeRange(start: .zero, duration: CMTime(seconds: 2, preferredTimescale: 600)),
            to: output
        ) { fraction in
            Task { @MainActor in box.last = max(box.last, fraction) }
        }
        try await expectLength(of: output, 2, accuracy: 0.15)
        let first = try await color(of: output, atSeconds: 0.4)
        let second = try await color(of: output, atSeconds: 1.6)
        XCTAssertTrue(isBlue(first), "the blue second should come first, got \(first)")
        XCTAssertTrue(isRed(second), "the red second should come last, got \(second)")

        let quiet = try await loudness(of: output, from: 0.2, to: 0.8)
        let loud = try await loudness(of: output, from: 1.2, to: 1.8)
        XCTAssertGreaterThan(loud, 0.1, "the tone should now be in the second half, got \(loud)")
        XCTAssertLessThan(quiet, loud * 0.2, "the first half should now be quiet: \(quiet) against \(loud)")
    }

    /// The copy once stalled about one time in four, when the file writer
    /// was waiting for sound while the copy waited for picture. Made twelve
    /// times here, each with a time limit far above the second or two it
    /// should take.
    func testABackwardsCopyWithSoundNeverStalls() async throws {
        let source = try await makeRedThenBlue(withSound: true)
        for round in 1...12 {
            let output = root.appendingPathComponent("round-\(round).mov")
            let began = Date()
            try await VideoReverser.reverse(
                sourceURL: source,
                range: CMTimeRange(start: .zero, duration: CMTime(seconds: 2, preferredTimescale: 600)),
                to: output
            ) { _ in }
            XCTAssertLessThan(Date().timeIntervalSince(began), 60, "round \(round) took far too long")
            try await expectLength(of: output, 2, accuracy: 0.15)
            let loud = try await loudness(of: output, from: 1.2, to: 1.8)
            XCTAssertGreaterThan(loud, 0.1, "round \(round) lost its sound")
            try? FileManager.default.removeItem(at: output)
        }
    }

    func testOnlyTheAskedPartIsTurnedRound() async throws {
        let source = try await makeRedThenBlue()
        let output = root.appendingPathComponent("part.mov")
        // From 0.5 s to 1.5 s: half a second of red, then half of blue.
        try await VideoReverser.reverse(
            sourceURL: source,
            range: CMTimeRange(
                start: CMTime(seconds: 0.5, preferredTimescale: 600), duration: CMTime(seconds: 1, preferredTimescale: 600)
            ),
            to: output
        ) { _ in }
        try await expectLength(of: output, 1, accuracy: 0.12)
        try await expect(isBlue, "blue", in: output, at: 0.2)
        try await expect(isRed, "red", in: output, at: 0.8)
    }

    func testAReversedClipExportsBackwards() async throws {
        var project = try store.create(name: "Backwards", canvas: .landscape16x9, frameRate: 30)
        let media = try await importVideo(at: try await makeRedThenBlue(), named: "two", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        let clip = project.timeline.clips[0]

        let folder = store.mediaDirectory(for: project.id)
        let id = UUID()
        let output = folder.appendingPathComponent("\(id.uuidString).mov")
        try await VideoReverser.reverse(
            sourceURL: folder.appendingPathComponent(media.fileName),
            range: CMTimeRange(start: clip.sourceStart.cmTime, duration: clip.sourceDuration.cmTime),
            to: output
        ) { _ in }
        let info = try await MediaImporter.inspect(url: output, displayName: "backwards")
        let reversed = MediaItem(
            id: id, fileName: output.lastPathComponent, originalName: "backwards", duration: info.duration,
            pixelWidth: info.pixelWidth, pixelHeight: info.pixelHeight, hasAudio: info.hasAudio, kind: .video
        )
        XCTAssertEqual(reversed.pixelWidth, 640)
        XCTAssertEqual(reversed.pixelHeight, 360)
        project.media.append(reversed)
        try TimelineEditor.applyReverse(clipID: clip.id, reversed: reversed, in: &project.timeline)

        let url = try await export(project)
        SampleExports.keep(url, as: "08-clip-backwards-720p")
        try await expectLength(of: url, 2, accuracy: 0.15)
        try await expect(isBlue, "blue", in: url, at: 0.4)
        try await expect(isRed, "red", in: url, at: 1.6)

        // And forwards again once it is turned back.
        try TimelineEditor.undoReverse(clipID: clip.id, in: &project.timeline)
        let forwards = try await export(project)
        try await expect(isRed, "red", in: forwards, at: 0.4)
        try await expect(isBlue, "blue", in: forwards, at: 1.6)
    }

    func testAVideoOnTopIsDrawnOverTheMainVideoWhileItLasts() async throws {
        var project = try store.create(name: "On top", canvas: .landscape16x9, frameRate: 30)
        let blue = root.appendingPathComponent("main.mov")
        try await FixtureVideo.make(at: blue, width: 640, height: 360, seconds: 3, red: 0, green: 0, blue: 255)
        let main = try await importVideo(at: blue, named: "main", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: main), to: &project.timeline)

        let white = root.appendingPathComponent("top.mov")
        try await FixtureVideo.make(at: white, width: 640, height: 360, seconds: 1, red: 255, green: 255, blue: 255)
        let top = try await importVideo(at: white, named: "top", into: &project)
        // From 1 s to 2 s, in the middle of the frame at its usual size.
        try TimelineEditor.addVideoOverlay(media: top, at: MediaTime(seconds: 1), in: &project.timeline)

        let url = try await export(project)
        SampleExports.keep(url, as: "09-video-on-top-720p")
        try await expectLength(of: url, 3, accuracy: 0.15)
        let before = try await color(of: url, atSeconds: 0.5)
        let during = try await color(of: url, atSeconds: 1.5)
        let corner = try await color(of: url, atSeconds: 1.5, x: 0.05, y: 0.05)
        let after = try await color(of: url, atSeconds: 2.6)
        XCTAssertTrue(isBlue(before), "only the main video before it starts, got \(before)")
        XCTAssertTrue(isWhite(during), "the video on top in the middle, got \(during)")
        XCTAssertTrue(isBlue(corner), "the main video around it, got \(corner)")
        XCTAssertTrue(isBlue(after), "only the main video after it ends, got \(after)")

        // Its edge is where its size says: 45% of the width, so it reaches
        // from 27.5% to 72.5% across.
        try await expect(isWhite, "white", in: url, at: 1.5, x: 0.32, y: 0.5)
        try await expect(isBlue, "blue", in: url, at: 1.5, x: 0.22, y: 0.5)
    }

    func testAVideoOnTopPlaysFromWhereItWasTrimmedTo() async throws {
        var project = try store.create(name: "Trimmed", canvas: .landscape16x9, frameRate: 30)
        let blue = root.appendingPathComponent("main.mov")
        try await FixtureVideo.make(at: blue, width: 640, height: 360, seconds: 3, red: 0, green: 255, blue: 0)
        let main = try await importVideo(at: blue, named: "main", into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: main), to: &project.timeline)

        let top = try await importVideo(at: try await makeRedThenBlue(), named: "two", into: &project)
        let id = try TimelineEditor.addVideoOverlay(media: top, at: .zero, in: &project.timeline)
        // Cut its first 0.8 s off: it now starts 0.8 s in, with 0.2 s of red left.
        try TimelineEditor.trimOverlay(
            id: id, edge: .leading, by: MediaTime(seconds: 0.8), mediaDuration: top.duration, in: &project.timeline
        )

        let url = try await export(project)
        let start = try await color(of: url, atSeconds: 0.4)
        let picture = try await color(of: url, atSeconds: 1.4)
        XCTAssertFalse(isRed(start) || isBlue(start), "nothing on top before it starts, got \(start)")
        XCTAssertTrue(isBlue(picture), "0.6 s into it, it is 1.4 s into its file: blue, got \(picture)")
        try await expect(isRed, "red", in: url, at: 0.9)
    }
}
