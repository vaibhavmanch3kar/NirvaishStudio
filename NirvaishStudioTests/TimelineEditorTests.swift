import XCTest
@testable import NirvaishStudio

final class MediaTimeTests: XCTestCase {
    func testSecondsRoundTrip() {
        XCTAssertEqual(MediaTime(seconds: 1.5).ticks, 90_000)
        XCTAssertEqual(MediaTime(ticks: 30_000).seconds, 0.5, accuracy: 1e-9)
        XCTAssertEqual(MediaTime(seconds: .nan), .zero)
    }

    func testArithmeticAndOrdering() {
        let a = MediaTime(seconds: 2)
        let b = MediaTime(seconds: 0.5)
        XCTAssertEqual(a + b, MediaTime(seconds: 2.5))
        XCTAssertEqual(a - b, MediaTime(seconds: 1.5))
        XCTAssertTrue(b < a)
        XCTAssertEqual(MediaTime(seconds: 5).clamped(.zero, a), a)
        XCTAssertEqual(MediaTime(seconds: -1).clamped(.zero, a), .zero)
    }

    func testSnapsToFrameBoundaries() {
        // At 30 fps a frame is 2 000 ticks.
        XCTAssertEqual(MediaTime(ticks: 2_900).snapped(toFrameRate: 30).ticks, 2_000)
        XCTAssertEqual(MediaTime(ticks: 3_100).snapped(toFrameRate: 30).ticks, 4_000)
        XCTAssertEqual(MediaTime(ticks: 1_250).snapped(toFrameRate: 24).ticks, 2_500)
    }

    func testTimecode() {
        XCTAssertEqual(MediaTime(seconds: 65.25).timecode, "1:05.25")
        XCTAssertEqual(MediaTime(seconds: 65.25).shortLabel, "1:05")
    }
}

final class CanvasPresetTests: XCTestCase {
    func testRenderSizes() {
        XCTAssertEqual(CanvasPreset.landscape16x9.renderSize(shortSide: 1080), PixelSize(width: 1920, height: 1080))
        XCTAssertEqual(CanvasPreset.portrait9x16.renderSize(shortSide: 1080), PixelSize(width: 1080, height: 1920))
        XCTAssertEqual(CanvasPreset.square1x1.renderSize(shortSide: 720), PixelSize(width: 720, height: 720))
        XCTAssertEqual(CanvasPreset.portrait4x5.renderSize(shortSide: 1080), PixelSize(width: 1080, height: 1350))
        XCTAssertEqual(CanvasPreset.portrait3x4.renderSize(shortSide: 1080), PixelSize(width: 1080, height: 1440))
        XCTAssertEqual(CanvasPreset.landscape4x3.renderSize(shortSide: 1080), PixelSize(width: 1440, height: 1080))
        XCTAssertEqual(CanvasPreset.cinematic21x9.renderSize(shortSide: 1080), PixelSize(width: 2520, height: 1080))
        for preset in CanvasPreset.allCases {
            for side in [480, 720, 1080, 2160] {
                let size = preset.renderSize(shortSide: side)
                XCTAssertEqual(size.width % 2, 0, "\(preset.title) at \(side)")
                XCTAssertEqual(size.height % 2, 0, "\(preset.title) at \(side)")
                XCTAssertEqual(min(size.width, size.height), side)
            }
        }
        XCTAssertEqual(CanvasPreset.landscape16x9.renderSize(shortSide: 2160), PixelSize(width: 3840, height: 2160))
    }

    func testRenderSizesAreAlwaysEven() {
        for preset in CanvasPreset.allCases {
            for side in [480, 720, 1080, 2160] {
                let size = preset.renderSize(shortSide: side)
                XCTAssertEqual(size.width % 2, 0, "\(preset) \(side)")
                XCTAssertEqual(size.height % 2, 0, "\(preset) \(side)")
            }
        }
    }
}

final class TimelineEditorTests: XCTestCase {
    private let mediaA = MediaItem(
        id: UUID(), fileName: "a.mov", originalName: "A",
        duration: MediaTime(seconds: 10), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
    )
    private let mediaB = MediaItem(
        id: UUID(), fileName: "b.mov", originalName: "B",
        duration: MediaTime(seconds: 4), pixelWidth: 1080, pixelHeight: 1920, hasAudio: false
    )

    private func makeTimeline() throws -> Timeline {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: mediaA), to: &timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: mediaB), to: &timeline)
        return timeline
    }

    func testAppendGivesBackToBackClips() throws {
        let timeline = try makeTimeline()
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.duration, MediaTime(seconds: 14))
        XCTAssertEqual(timeline.startTime(ofClipAt: 1), MediaTime(seconds: 10))
        XCTAssertEqual(timeline.clipIndex(containing: MediaTime(seconds: 9.99)), 0)
        XCTAssertEqual(timeline.clipIndex(containing: MediaTime(seconds: 10)), 1)
        XCTAssertNil(timeline.clipIndex(containing: MediaTime(seconds: 14)))
    }

    func testAppendRejectsEmptyClip() {
        var timeline = Timeline()
        let empty = Clip(mediaID: mediaA.id, sourceStart: .zero, duration: .zero)
        XCTAssertThrowsError(try TimelineEditor.append(empty, to: &timeline))
        XCTAssertTrue(timeline.clips.isEmpty)
    }

    func testSplitKeepsTotalDurationAndSourceContinuity() throws {
        var timeline = try makeTimeline()
        let halves = try TimelineEditor.split(at: MediaTime(seconds: 3), in: &timeline)
        XCTAssertEqual(timeline.clips.count, 3)
        XCTAssertEqual(timeline.duration, MediaTime(seconds: 14))
        let first = timeline.clips[0]
        let second = timeline.clips[1]
        XCTAssertEqual(first.id, halves.first)
        XCTAssertEqual(second.id, halves.second)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.duration, MediaTime(seconds: 3))
        XCTAssertEqual(second.sourceStart, MediaTime(seconds: 3))
        XCTAssertEqual(second.duration, MediaTime(seconds: 7))
        XCTAssertEqual(first.sourceEnd, second.sourceStart)
    }

    func testSplitInsideSecondClipUsesItsOwnOffset() throws {
        var timeline = try makeTimeline()
        try TimelineEditor.split(at: MediaTime(seconds: 11), in: &timeline)
        XCTAssertEqual(timeline.clips[1].duration, MediaTime(seconds: 1))
        XCTAssertEqual(timeline.clips[2].sourceStart, MediaTime(seconds: 1))
        XCTAssertEqual(timeline.clips[2].duration, MediaTime(seconds: 3))
    }

    func testSplitTooCloseToEdgeOrOutsideFails() throws {
        var timeline = try makeTimeline()
        let before = timeline
        XCTAssertThrowsError(try TimelineEditor.split(at: MediaTime(seconds: 0.01), in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .tooCloseToEdge)
        }
        XCTAssertThrowsError(try TimelineEditor.split(at: MediaTime(seconds: 9.99), in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .tooCloseToEdge)
        }
        XCTAssertThrowsError(try TimelineEditor.split(at: MediaTime(seconds: 20), in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .noClipAtPlayhead)
        }
        XCTAssertEqual(timeline, before)
    }

    func testTrimLeadingMovesSourceStartAndShortens() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: 2), in: &timeline)
        XCTAssertEqual(timeline.clips[0].sourceStart, MediaTime(seconds: 2))
        XCTAssertEqual(timeline.clips[0].duration, MediaTime(seconds: 8))
        // Dragging back out past the start of the source stops at zero.
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: -5), in: &timeline)
        XCTAssertEqual(timeline.clips[0].sourceStart, .zero)
        XCTAssertEqual(timeline.clips[0].duration, MediaTime(seconds: 10))
    }

    func testTrimLeadingNeverGoesBelowMinimum() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: 60), in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration, TimelineEditor.minimumClipDuration)
        XCTAssertEqual(timeline.clips[0].sourceEnd, MediaTime(seconds: 10))
    }

    func testTrimTrailingClampsToSourceAndMinimum() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: -4), mediaDuration: mediaA.duration, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration, MediaTime(seconds: 6))
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: 99), mediaDuration: mediaA.duration, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration, MediaTime(seconds: 10))
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: -99), mediaDuration: mediaA.duration, in: &timeline)
        XCTAssertEqual(timeline.clips[0].duration, TimelineEditor.minimumClipDuration)
    }

    func testRemoveRipples() throws {
        var timeline = try makeTimeline()
        let removed = try TimelineEditor.remove(clipID: timeline.clips[0].id, from: &timeline)
        XCTAssertEqual(removed.mediaID, mediaA.id)
        XCTAssertEqual(timeline.clips.count, 1)
        XCTAssertEqual(timeline.startTime(ofClipAt: 0), .zero)
        XCTAssertEqual(timeline.duration, MediaTime(seconds: 4))
        XCTAssertThrowsError(try TimelineEditor.remove(clipID: UUID(), from: &timeline))
    }

    func testDuplicateInsertsCopyAfterOriginal() throws {
        var timeline = try makeTimeline()
        let original = timeline.clips[0]
        let copyID = try TimelineEditor.duplicate(clipID: original.id, in: &timeline)
        XCTAssertEqual(timeline.clips.count, 3)
        XCTAssertEqual(timeline.clips[1].id, copyID)
        XCTAssertNotEqual(copyID, original.id)
        XCTAssertEqual(timeline.clips[1].mediaID, original.mediaID)
        XCTAssertEqual(timeline.clips[1].duration, original.duration)
    }

    func testMoveReorders() throws {
        var timeline = try makeTimeline()
        let firstID = timeline.clips[0].id
        try TimelineEditor.move(clipID: firstID, toIndex: 1, in: &timeline)
        XCTAssertEqual(timeline.clips[1].id, firstID)
        XCTAssertEqual(timeline.duration, MediaTime(seconds: 14))
        XCTAssertThrowsError(try TimelineEditor.move(clipID: firstID, toIndex: 5, in: &timeline))
    }

    func testVolumeIsClamped() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.setVolume(clipID: id, volume: 9, in: &timeline)
        XCTAssertEqual(timeline.clips[0].volume, 2)
        try TimelineEditor.setVolume(clipID: id, volume: -1, in: &timeline)
        XCTAssertEqual(timeline.clips[0].volume, 0)
    }

    func testSanitizeDropsOrphansAndClampsRanges() throws {
        var timeline = try makeTimeline()
        timeline.clips[0].sourceStart = MediaTime(seconds: 8)
        timeline.clips[0].duration = MediaTime(seconds: 50)
        timeline.clips.append(Clip(mediaID: UUID(), sourceStart: .zero, duration: MediaTime(seconds: 1)))
        let dropped = TimelineEditor.sanitize(&timeline, media: [mediaA, mediaB])
        XCTAssertEqual(dropped, 1)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].duration, MediaTime(seconds: 2))
    }
}

final class EditHistoryTests: XCTestCase {
    private func timeline(clipCount: Int) -> Timeline {
        var timeline = Timeline()
        timeline.clips = (0..<clipCount).map { _ in
            Clip(mediaID: UUID(), sourceStart: .zero, duration: MediaTime(seconds: 1))
        }
        return timeline
    }

    func testUndoThenRedoRestoresStates() {
        var history = EditHistory()
        let zero = timeline(clipCount: 0)
        let one = timeline(clipCount: 1)
        let two = timeline(clipCount: 2)
        history.record(zero)
        history.record(one)
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)

        XCTAssertEqual(history.undo(current: two), one)
        XCTAssertEqual(history.undo(current: one), zero)
        XCTAssertNil(history.undo(current: zero))
        XCTAssertEqual(history.redo(current: zero), one)
        XCTAssertEqual(history.redo(current: one), two)
        XCTAssertNil(history.redo(current: two))
    }

    func testNewEditClearsRedo() {
        var history = EditHistory()
        history.record(timeline(clipCount: 0))
        _ = history.undo(current: timeline(clipCount: 1))
        XCTAssertTrue(history.canRedo)
        history.record(timeline(clipCount: 0))
        XCTAssertFalse(history.canRedo)
    }

    func testHistoryIsBounded() {
        var history = EditHistory()
        history.limit = 5
        for count in 0..<20 {
            history.record(timeline(clipCount: count))
        }
        XCTAssertEqual(history.undoStack.count, 5)
    }
}
