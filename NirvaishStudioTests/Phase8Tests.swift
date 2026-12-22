import XCTest
@testable import NirvaishStudio

// Rows of the timeline that are locked, muted or hidden.

private func rowMedia(_ seconds: Double, name: String) -> MediaItem {
    MediaItem(
        id: UUID(), fileName: "\(name).mov", originalName: name, duration: MediaTime(seconds: seconds),
        pixelWidth: 640, pixelHeight: 360, hasAudio: true, kind: .video
    )
}

private func title(_ string: String) -> OverlayContent {
    .text(TextStyle(text: string))
}

final class TimelineRowTests: XCTestCase {
    /// Ten seconds of video in two clips, two titles that overlap (so they
    /// sit on two rows) and one sound clip.
    private func makeTimeline() throws -> (timeline: Timeline, lower: UUID, upper: UUID, sound: UUID) {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: rowMedia(5, name: "a")), to: &timeline)
        try TimelineEditor.append(TimelineEditor.makeClip(for: rowMedia(5, name: "b")), to: &timeline)
        let lower = try TimelineEditor.addOverlay(title("lower"), at: .zero, size: 0.07, in: &timeline)
        let upper = try TimelineEditor.addOverlay(title("upper"), at: MediaTime(seconds: 1), size: 0.07, in: &timeline)
        let music = MediaItem(
            id: UUID(), fileName: "m.wav", originalName: "m", duration: MediaTime(seconds: 4),
            pixelWidth: 0, pixelHeight: 0, hasAudio: true, kind: .audio
        )
        let sound = try TimelineEditor.addAudio(media: music, at: .zero, in: &timeline)
        XCTAssertEqual(timeline.overlays.map(\.lane), [0, 1])
        return (timeline, lower, upper, sound)
    }

    func testRowsAreListedTopToBottom() throws {
        let timeline = try makeTimeline().timeline
        XCTAssertEqual(timeline.rows, [.overlay(1), .overlay(0), .main, .audio(0)])
        XCTAssertEqual(timeline.rows.map(\.key), ["overlay-1", "overlay-0", "main", "audio-0"])
    }

    func testARowStartsWithNothingSwitchedOnAndStoresOnlyWhatIsSet() throws {
        var timeline = try makeTimeline().timeline
        XCTAssertTrue(timeline.state(of: .main).isDefault)
        XCTAssertTrue(timeline.rowStates.isEmpty)

        TimelineEditor.setRowState(RowState(isLocked: true), of: .main, in: &timeline)
        XCTAssertTrue(timeline.state(of: .main).isLocked)
        XCTAssertEqual(timeline.rowStates.count, 1)

        TimelineEditor.setRowState(RowState(), of: .main, in: &timeline)
        XCTAssertTrue(timeline.rowStates.isEmpty, "a row with nothing switched on is not stored")
    }

    func testOnlyLayerRowsCanBeHidden() throws {
        var timeline = try makeTimeline().timeline
        TimelineEditor.setRowState(RowState(isHidden: true), of: .main, in: &timeline)
        XCTAssertFalse(timeline.state(of: .main).isHidden)
        TimelineEditor.setRowState(RowState(isHidden: true), of: .audio(0), in: &timeline)
        XCTAssertFalse(timeline.state(of: .audio(0)).isHidden)
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(0), in: &timeline)
        XCTAssertTrue(timeline.state(of: .overlay(0)).isHidden)
    }

    func testOnlyRowsWithSoundOfferMute() throws {
        var made = try makeTimeline()
        XCTAssertTrue(made.timeline.rowHasSound(.main))
        XCTAssertTrue(made.timeline.rowHasSound(.audio(0)))
        XCTAssertFalse(made.timeline.rowHasSound(.overlay(0)), "titles make no sound")
        try TimelineEditor.addVideoOverlay(media: rowMedia(2, name: "top"), at: MediaTime(seconds: 6), in: &made.timeline)
        XCTAssertTrue(made.timeline.rowHasSound(.overlay(0)), "a video on top does")
    }

    // MARK: What is played and exported

    func testAHiddenRowIsLeftOutOfWhatIsPlayed() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(1), in: &made.timeline)
        let played = made.timeline.rendered()
        XCTAssertEqual(played.overlays.map(\.id), [made.lower])
        XCTAssertEqual(played.duration, made.timeline.duration)
        XCTAssertEqual(made.timeline.overlays.count, 2, "the project itself keeps the item")
    }

    func testAMutedRowIsSilentInWhatIsPlayed() throws {
        var made = try makeTimeline()
        try TimelineEditor.addVideoOverlay(media: rowMedia(2, name: "top"), at: MediaTime(seconds: 6), in: &made.timeline)
        TimelineEditor.setRowState(RowState(isMuted: true), of: .main, in: &made.timeline)
        TimelineEditor.setRowState(RowState(isMuted: true), of: .audio(0), in: &made.timeline)
        TimelineEditor.setRowState(RowState(isMuted: true), of: .overlay(0), in: &made.timeline)

        let played = made.timeline.rendered()
        XCTAssertTrue(played.clips.allSatisfy(\.isMuted))
        XCTAssertTrue(played.audioClips.allSatisfy(\.isMuted))
        XCTAssertTrue(played.overlays.filter { $0.lane == 0 }.allSatisfy(\.isMuted))
        XCTAssertFalse(played.overlays.contains { $0.lane == 1 && $0.isMuted })
        // The switches on the items themselves are untouched.
        XCTAssertFalse(made.timeline.clips.contains(where: \.isMuted))
        XCTAssertFalse(made.timeline.audioClips.contains(where: \.isMuted))
    }

    func testNothingSwitchedOnPlaysTheTimelineAsItIs() throws {
        let timeline = try makeTimeline().timeline
        XCTAssertEqual(timeline.rendered(), timeline)
    }

    func testTheExportNoteCountsHiddenAndMutedRows() throws {
        var made = try makeTimeline()
        XCTAssertNil(made.timeline.leftOutSummary)
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(1), in: &made.timeline)
        XCTAssertEqual(
            made.timeline.leftOutSummary, "1 row is hidden. The export leaves them out, as the preview does."
        )
        TimelineEditor.setRowState(RowState(isMuted: true), of: .main, in: &made.timeline)
        TimelineEditor.setRowState(RowState(isMuted: true), of: .audio(0), in: &made.timeline)
        XCTAssertEqual(
            made.timeline.leftOutSummary,
            "1 row is hidden and 2 rows are muted. The export leaves them out, as the preview does."
        )
        // A lock changes nothing about what is exported.
        var locked = try makeTimeline().timeline
        TimelineEditor.setRowState(RowState(isLocked: true), of: .main, in: &locked)
        XCTAssertNil(locked.leftOutSummary)
    }

    // MARK: Locks

    func testAChangeToALockedRowIsNoticed() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isLocked: true), of: .overlay(0), in: &made.timeline)
        let before = made.timeline

        var moved = before
        try TimelineEditor.moveOverlay(id: made.lower, toStart: MediaTime(seconds: 6), in: &moved)
        XCTAssertTrue(before.lockedRowsDiffer(from: moved), "the title on the locked row moved")

        var removed = before
        try TimelineEditor.removeOverlay(id: made.lower, from: &removed)
        XCTAssertTrue(before.lockedRowsDiffer(from: removed))

        var other = before
        try TimelineEditor.moveOverlay(id: made.upper, toStart: MediaTime(seconds: 6), in: &other)
        XCTAssertFalse(before.lockedRowsDiffer(from: other), "the other row is free to change")

        var split = before
        _ = try TimelineEditor.split(at: MediaTime(seconds: 2), in: &split)
        XCTAssertFalse(before.lockedRowsDiffer(from: split), "the main row is not locked")
    }

    func testALockedMainRowNoticesSplitsAndMutes() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isLocked: true), of: .main, in: &made.timeline)
        let before = made.timeline

        var split = before
        _ = try TimelineEditor.split(at: MediaTime(seconds: 2), in: &split)
        XCTAssertTrue(before.lockedRowsDiffer(from: split))

        var muted = before
        try TimelineEditor.setMuted(clipID: before.clips[0].id, muted: true, in: &muted)
        XCTAssertTrue(before.lockedRowsDiffer(from: muted))

        // Switching the row's own switches is not a change to what is on it.
        var unlocked = before
        TimelineEditor.setRowState(RowState(), of: .main, in: &unlocked)
        XCTAssertFalse(before.lockedRowsDiffer(from: unlocked))
    }

    func testNewAndMovedItemsKeepOffALockedRow() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isLocked: true), of: .overlay(0), in: &made.timeline)
        let before = made.timeline

        // Row 1 has room at 6 s, and so would row 0 if it were not locked.
        let added = try TimelineEditor.addOverlay(title("new"), at: MediaTime(seconds: 6), size: 0.07, in: &made.timeline)
        XCTAssertEqual(made.timeline.overlays.first { $0.id == added }?.lane, 1)

        try TimelineEditor.moveOverlay(id: made.upper, toStart: MediaTime(seconds: 2), in: &made.timeline)
        XCTAssertEqual(made.timeline.overlays.first { $0.id == made.upper }?.lane, 1)

        let copy = try TimelineEditor.duplicateOverlay(id: made.lower, in: &made.timeline)
        XCTAssertNotEqual(made.timeline.overlays.first { $0.id == copy }?.lane, 0)
        XCTAssertFalse(before.lockedRowsDiffer(from: made.timeline), "none of this touched the locked row")
    }

    func testWithoutALockItemsStillDropToTheLowestFreeRow() throws {
        var made = try makeTimeline()
        try TimelineEditor.moveOverlay(id: made.upper, toStart: MediaTime(seconds: 6), in: &made.timeline)
        XCTAssertEqual(made.timeline.overlays.first { $0.id == made.upper }?.lane, 0)
    }

    // MARK: Rows keep what was switched on

    func testAnItemOnAHiddenRowStaysThereWhenMoved() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(1), in: &made.timeline)
        // Row 0 is free at 6 s, but moving a hidden title must not show it.
        try TimelineEditor.moveOverlay(id: made.upper, toStart: MediaTime(seconds: 6), in: &made.timeline)
        XCTAssertEqual(made.timeline.overlays.first { $0.id == made.upper }?.lane, 1)
        try TimelineEditor.trimOverlay(
            id: made.upper, edge: .trailing, by: MediaTime(seconds: -1), in: &made.timeline
        )
        XCTAssertEqual(made.timeline.overlays.first { $0.id == made.upper }?.lane, 1)
        XCTAssertEqual(made.timeline.rendered().overlays.map(\.id), [made.lower])
    }

    func testAnEmptiedRowForgetsWhatWasSwitchedOn() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(1), in: &made.timeline)
        TimelineEditor.setRowState(RowState(isMuted: true), of: .audio(0), in: &made.timeline)
        try TimelineEditor.removeOverlay(id: made.upper, from: &made.timeline)
        made.timeline.pruneRowStates()
        XCTAssertTrue(made.timeline.state(of: .overlay(1)).isDefault)
        XCTAssertTrue(made.timeline.state(of: .audio(0)).isMuted, "the sound row still has its clip")
    }

    // MARK: Saving

    func testRowSwitchesSurviveSavingAndLoading() throws {
        var made = try makeTimeline()
        TimelineEditor.setRowState(RowState(isLocked: true, isMuted: true), of: .main, in: &made.timeline)
        TimelineEditor.setRowState(RowState(isHidden: true), of: .overlay(1), in: &made.timeline)
        let loaded = try JSONDecoder().decode(Timeline.self, from: JSONEncoder().encode(made.timeline))
        XCTAssertEqual(loaded, made.timeline)
        XCTAssertTrue(loaded.state(of: .main).isLocked)
        XCTAssertTrue(loaded.state(of: .main).isMuted)
        XCTAssertTrue(loaded.state(of: .overlay(1)).isHidden)
    }

    func testATimelineSavedBeforeRowSwitchesStillOpens() throws {
        let old = Data(#"{"tracks":[],"overlays":[],"audioClips":[]}"#.utf8)
        let loaded = try JSONDecoder().decode(Timeline.self, from: old)
        XCTAssertTrue(loaded.rowStates.isEmpty)
        XCTAssertEqual(Project.currentFormatVersion, 6)
    }
}
