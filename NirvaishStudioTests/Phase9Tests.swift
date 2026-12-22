import XCTest
@testable import NirvaishStudio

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
