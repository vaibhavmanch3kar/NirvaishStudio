import XCTest
@testable import NirvaishStudio

/// What a tap on the timeline does, playing and still.
final class TimelineTapTests: XCTestCase {
    private let first = EditorSelection.clip(UUID())
    private let second = EditorSelection.clip(UUID())

    func testATapWhilePlayingStopsThereAndSelectsTheItem() {
        let outcome = TimelineTap.outcome(isPlaying: true, selection: nil, target: first)
        XCTAssertEqual(outcome, TimelineTap.Outcome(selection: first, stopsAtTap: true))
    }

    func testATapWhilePlayingKeepsHoldOfTheItemAlreadySelected() {
        // With the video still this tap would let go of it.
        let outcome = TimelineTap.outcome(isPlaying: true, selection: first, target: first)
        XCTAssertEqual(outcome, TimelineTap.Outcome(selection: first, stopsAtTap: true))
    }

    func testATapOnAnEmptyPartWhilePlayingStopsThereWithNothingSelected() {
        let outcome = TimelineTap.outcome(isPlaying: true, selection: first, target: nil)
        XCTAssertEqual(outcome, TimelineTap.Outcome(selection: nil, stopsAtTap: true))
    }

    func testATapWithTheVideoStillSelectsWithoutMovingThePlayhead() {
        let outcome = TimelineTap.outcome(isPlaying: false, selection: nil, target: first)
        XCTAssertEqual(outcome, TimelineTap.Outcome(selection: first, stopsAtTap: false))
        let other = TimelineTap.outcome(isPlaying: false, selection: first, target: second)
        XCTAssertEqual(other, TimelineTap.Outcome(selection: second, stopsAtTap: false))
    }

    func testASecondTapWithTheVideoStillLetsGo() {
        let outcome = TimelineTap.outcome(isPlaying: false, selection: first, target: first)
        XCTAssertEqual(outcome, TimelineTap.Outcome(selection: nil, stopsAtTap: false))
        let empty = TimelineTap.outcome(isPlaying: false, selection: first, target: nil)
        XCTAssertEqual(empty, TimelineTap.Outcome(selection: nil, stopsAtTap: false))
    }
}

/// The glass look must not cost readability.
final class GlassLookTests: XCTestCase {
    func testWhiteTextIsReadableOnBothEndsOfTheButtonGradient() {
        XCTAssertEqual(Theme.accentGradientStops.count, 2)
        for stop in Theme.accentGradientStops {
            let contrast = Theme.contrastWithWhite(red: stop.red, green: stop.green, blue: stop.blue)
            XCTAssertGreaterThanOrEqual(contrast, 4.5, "White text on \(stop) has contrast \(contrast)")
        }
    }

    func testTheContrastFormulaAgreesWithKnownValues() {
        XCTAssertEqual(Theme.contrastWithWhite(red: 0, green: 0, blue: 0), 21, accuracy: 0.01)
        XCTAssertEqual(Theme.contrastWithWhite(red: 1, green: 1, blue: 1), 1, accuracy: 0.01)
    }

    @MainActor
    func testNothingMovesWhenReduceMotionIsOn() {
        XCTAssertNil(Theme.motion(reduced: true))
        XCTAssertNotNil(Theme.motion(reduced: false))
    }
}
