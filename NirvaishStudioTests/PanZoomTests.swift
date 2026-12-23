import AVFoundation
import CoreGraphics
import UIKit
import XCTest
@testable import NirvaishStudio

// Pan & Zoom: the arithmetic, the timeline rules, the editor's session, and
// real exported files measured pixel by pixel.

private func video(_ seconds: Double, name: String = "clip", width: Int = 640, height: Int = 360) -> MediaItem {
    MediaItem(
        id: UUID(), fileName: "\(name).mov", originalName: name, duration: MediaTime(seconds: seconds),
        pixelWidth: width, pixelHeight: height, hasAudio: false, kind: .video
    )
}

private func oneClipTimeline(seconds: Double = 4) throws -> (timeline: Timeline, media: MediaItem) {
    let media = video(seconds)
    var timeline = Timeline()
    try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &timeline)
    return (timeline, media)
}

private func assertBox(
    _ box: FrameBox, _ expected: FrameBox, accuracy: Double = 1e-9, _ message: String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertEqual(box.zoom, expected.zoom, accuracy: accuracy, "zoom \(message)", file: file, line: line)
    XCTAssertEqual(box.offsetX, expected.offsetX, accuracy: accuracy, "across \(message)", file: file, line: line)
    XCTAssertEqual(box.offsetY, expected.offsetY, accuracy: accuracy, "down \(message)", file: file, line: line)
}

// MARK: Easing and paths

final class PanZoomEasingTests: XCTestCase {
    func testEveryEasingStartsAtNoneEndsAtAllAndNeverGoesBack() {
        for easing in MotionEasing.allCases {
            XCTAssertEqual(easing.value(0), 0, accuracy: 1e-12)
            XCTAssertEqual(easing.value(1), 1, accuracy: 1e-12)
            XCTAssertEqual(easing.value(-3), 0, accuracy: 1e-12)
            XCTAssertEqual(easing.value(7), 1, accuracy: 1e-12)
            var last = 0.0
            for step in 0...100 {
                let value = easing.value(Double(step) / 100)
                XCTAssertGreaterThanOrEqual(value, last - 1e-12, "\(easing) went backwards at \(step)")
                last = value
            }
        }
    }

    func testEasingShapes() {
        XCTAssertEqual(MotionEasing.linear.value(0.5), 0.5, accuracy: 1e-12)
        XCTAssertEqual(MotionEasing.easeIn.value(0.5), 0.25, accuracy: 1e-12)
        XCTAssertEqual(MotionEasing.easeOut.value(0.5), 0.75, accuracy: 1e-12)
        XCTAssertEqual(MotionEasing.easeInOut.value(0.5), 0.5, accuracy: 1e-12)
        XCTAssertLessThan(MotionEasing.easeInOut.value(0.2), 0.2)
        XCTAssertGreaterThan(MotionEasing.easeInOut.value(0.8), 0.8)
    }

    func testAReversedEasingIsTheSameCurvePlayedBackwards() {
        for easing in MotionEasing.allCases {
            for step in 0...20 {
                let time = Double(step) / 20
                XCTAssertEqual(easing.reversed.value(time), 1 - easing.value(1 - time), accuracy: 1e-12)
            }
        }
    }

    func testTwoPartsOfACurveJoinIntoTheWhole() {
        for easing in MotionEasing.allCases {
            let whole = EasingSpan(easing: easing)
            let cut = 0.37
            let first = whole.part(0, cut)
            let second = whole.part(cut, 1)
            let atCut = whole.value(cut)
            for step in 0...20 {
                let local = Double(step) / 20
                XCTAssertEqual(first.value(local) * atCut, whole.value(cut * local), accuracy: 1e-9)
                XCTAssertEqual(
                    atCut + second.value(local) * (1 - atCut), whole.value(cut + (1 - cut) * local), accuracy: 1e-9
                )
            }
        }
    }
}

final class MotionPathTests: XCTestCase {
    private let start = FrameBox(zoom: 1, offsetX: 0, offsetY: 0)

    func testLinkedPositionsNeverMove() {
        let path = MotionPath(start: FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: -0.1), motion: nil)
        XCTAssertFalse(path.isMoving)
        for step in 0...10 {
            assertBox(path.box(at: Double(step) / 10), FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: -0.1))
        }
    }

    func testZoomInZoomOutAndPan() {
        let zoomIn = MotionPath(start: start, motion: ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0))
        XCTAssertTrue(zoomIn.isMoving)
        assertBox(zoomIn.box(at: 0), FrameBox(zoom: 1))
        assertBox(zoomIn.box(at: 0.5), FrameBox(zoom: 1.5))
        assertBox(zoomIn.box(at: 1), FrameBox(zoom: 2))

        let zoomOut = MotionPath(start: FrameBox(zoom: 2), motion: ClipMotion(endZoom: 1, endOffsetX: 0, endOffsetY: 0))
        assertBox(zoomOut.box(at: 0.25), FrameBox(zoom: 1.75))

        let pan = MotionPath(
            start: FrameBox(zoom: 1.5, offsetX: -0.25, offsetY: 0),
            motion: ClipMotion(endZoom: 1.5, endOffsetX: 0.25, endOffsetY: 0)
        )
        assertBox(pan.box(at: 0.5), FrameBox(zoom: 1.5, offsetX: 0, offsetY: 0))
        assertBox(pan.box(at: 0.9), FrameBox(zoom: 1.5, offsetX: 0.2, offsetY: 0))
    }

    func testTheMoveCanTakeOnlyPartOfTheClip() {
        var motion = ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0)
        motion.moveStart = 0.25
        motion.moveEnd = 0.75
        let path = MotionPath(start: start, motion: motion)
        assertBox(path.box(at: 0), FrameBox(zoom: 1))
        assertBox(path.box(at: 0.25), FrameBox(zoom: 1))
        assertBox(path.box(at: 0.5), FrameBox(zoom: 1.5))
        assertBox(path.box(at: 0.75), FrameBox(zoom: 2))
        assertBox(path.box(at: 1), FrameBox(zoom: 2))
    }

    func testEasingChangesThePaceNotTheEnds() {
        var motion = ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0)
        motion.ease = EasingSpan(easing: .easeIn)
        let path = MotionPath(start: start, motion: motion)
        assertBox(path.box(at: 0), FrameBox(zoom: 1))
        assertBox(path.box(at: 0.5), FrameBox(zoom: 1.25))
        assertBox(path.box(at: 1), FrameBox(zoom: 2))
    }

    func testExtraPositionsAreVisitedInOrder() {
        var motion = ClipMotion(endZoom: 1, endOffsetX: 0, endOffsetY: 0)
        motion.keyframes = [
            MotionKeyframe(position: 0.5, box: FrameBox(zoom: 2, offsetX: 0.2, offsetY: 0)),
        ]
        let path = MotionPath(start: start, motion: motion)
        assertBox(path.box(at: 0.25), FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: 0))
        assertBox(path.box(at: 0.5), FrameBox(zoom: 2, offsetX: 0.2, offsetY: 0))
        assertBox(path.box(at: 0.75), FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: 0))
        assertBox(path.box(at: 1), FrameBox(zoom: 1))
    }

    private func samplePaths() -> [MotionPath] {
        var paths: [MotionPath] = []
        for easing in MotionEasing.allCases {
            var simple = ClipMotion(endZoom: 2.4, endOffsetX: 0.3, endOffsetY: -0.2)
            simple.ease = EasingSpan(easing: easing)
            paths.append(MotionPath(start: start, motion: simple))

            var windowed = simple
            windowed.moveStart = 0.2
            windowed.moveEnd = 0.7
            paths.append(MotionPath(start: FrameBox(zoom: 1.2, offsetX: -0.1, offsetY: 0.05), motion: windowed))

            var keyed = simple
            keyed.keyframes = [
                MotionKeyframe(position: 0.3, box: FrameBox(zoom: 3, offsetX: -0.4, offsetY: 0.1), ease: EasingSpan(easing: .easeOut)),
                MotionKeyframe(position: 0.6, box: FrameBox(zoom: 1.1, offsetX: 0, offsetY: 0), ease: EasingSpan(easing: easing)),
            ]
            paths.append(MotionPath(start: start, motion: keyed))
        }
        return paths
    }

    func testSplittingKeepsThePictureWhereItWasAtEveryMoment() {
        for path in samplePaths() {
            for cut in [0.1, 0.25, 0.3, 0.45, 0.5, 0.6, 0.65, 0.9] {
                let halves = path.split(at: cut)
                for step in 0...200 {
                    let time = Double(step) / 200
                    let expected = path.box(at: time)
                    let got = time < cut
                        ? halves.first.box(at: time / cut)
                        : halves.second.box(at: (time - cut) / (1 - cut))
                    assertBox(got, expected, accuracy: 1e-9, "cut \(cut) at \(time)")
                }
                // No jump at the cut itself.
                assertBox(halves.first.box(at: 1), halves.second.box(at: 0), accuracy: 1e-9, "at the cut \(cut)")
            }
        }
    }

    func testSplitSettingsRebuildTheSamePaths() {
        for path in samplePaths() {
            let halves = path.split(at: 0.4)
            for half in [halves.first, halves.second] {
                let settings = half.settings
                let rebuilt = MotionPath(start: settings.start, motion: settings.motion)
                for step in 0...50 {
                    let time = Double(step) / 50
                    assertBox(rebuilt.box(at: time), half.box(at: time), accuracy: 1e-9)
                }
            }
        }
    }

    func testReversingPlaysTheMoveBackwards() {
        for path in samplePaths() {
            let reversed = path.reversed
            for step in 0...100 {
                let time = Double(step) / 100
                assertBox(reversed.box(at: time), path.box(at: 1 - time), accuracy: 1e-9, "at \(time)")
            }
        }
    }

    func testSwappingExchangesTheEnds() {
        let path = MotionPath(start: start, motion: ClipMotion(endZoom: 2, endOffsetX: 0.3, endOffsetY: 0))
        let swapped = path.swappingEnds
        assertBox(swapped.box(at: 0), FrameBox(zoom: 2, offsetX: 0.3, offsetY: 0))
        assertBox(swapped.box(at: 1), FrameBox(zoom: 1))
    }

    func testAddingAPositionLeavesTheMoveUnchanged() {
        for original in samplePaths() {
            var path = original
            let index = path.insertStop(at: 0.42)
            XCTAssertNotNil(index)
            for step in 0...100 {
                let time = Double(step) / 100
                assertBox(path.box(at: time), original.box(at: time), accuracy: 1e-9, "at \(time)")
            }
        }
        var path = MotionPath(start: start, motion: ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0))
        XCTAssertNil(path.insertStop(at: 0), "no position on top of Start")
        XCTAssertNil(path.insertStop(at: 1), "no position on top of End")
        XCTAssertNotNil(path.insertStop(at: 0.5))
        XCTAssertNil(path.insertStop(at: 0.5), "no two positions at one moment")
    }

    func testMotionIsCleanedUp() {
        var motion = ClipMotion(endZoom: 99, endOffsetX: -9, endOffsetY: .nan)
        motion.moveStart = 0.9
        motion.moveEnd = 0.2
        motion.keyframes = [
            MotionKeyframe(position: 0.8, box: FrameBox(zoom: 0.01)),
            MotionKeyframe(position: -1, box: FrameBox(zoom: 2)),
            MotionKeyframe(position: .infinity, box: FrameBox(zoom: 2)),
        ]
        let cleaned = motion.clamped()
        XCTAssertEqual(cleaned.endZoom, ClipFraming.zoomRange.upperBound)
        XCTAssertEqual(cleaned.endOffsetX, ClipFraming.offsetRange.lowerBound)
        XCTAssertEqual(cleaned.endOffsetY, 0)
        XCTAssertGreaterThan(cleaned.moveEnd, cleaned.moveStart)
        XCTAssertEqual(cleaned.keyframes.count, 2)
        XCTAssertEqual(cleaned.keyframes[0].position, 0)
        XCTAssertEqual(cleaned.keyframes[1].box.zoom, ClipFraming.zoomRange.lowerBound)

        var crowded = ClipMotion()
        crowded.keyframes = (0..<60).map { MotionKeyframe(position: Double($0) / 60, box: FrameBox()) }
        XCTAssertEqual(crowded.clamped().keyframes.count, ClipMotion.mostKeyframes)
    }
}

// MARK: Geometry, gestures and presets

final class PictureGeometryTests: XCTestCase {
    private let same = PictureGeometry(pictureAspect: 16.0 / 9.0, canvasAspect: 16.0 / 9.0, mode: .fill)

    func testSizeForFitAndFill() {
        // A wide picture in a tall canvas.
        let fit = PictureGeometry(pictureAspect: 16.0 / 9.0, canvasAspect: 9.0 / 16.0, mode: .fit)
        XCTAssertEqual(fit.size(zoom: 1).width, 1, accuracy: 1e-9)
        XCTAssertEqual(fit.size(zoom: 1).height, 81.0 / 256.0, accuracy: 1e-9)
        let fill = PictureGeometry(pictureAspect: 16.0 / 9.0, canvasAspect: 9.0 / 16.0, mode: .fill)
        XCTAssertEqual(fill.size(zoom: 1).height, 1, accuracy: 1e-9)
        XCTAssertEqual(fill.size(zoom: 1).width, 256.0 / 81.0, accuracy: 1e-9)
        XCTAssertEqual(fill.size(zoom: 2).width, 512.0 / 81.0, accuracy: 1e-9)
    }

    func testTurnedPicturesSwapTheirSides() {
        var framing = ClipFraming()
        framing.quarterTurns = 1
        let geometry = PictureGeometry(pixelWidth: 1920, pixelHeight: 1080, framing: framing, canvasAspect: 1)
        XCTAssertEqual(geometry.pictureAspect, 1080.0 / 1920.0, accuracy: 1e-9)
    }

    func testAFilledPictureCanNeverShowAGap() {
        for (picture, canvas) in [(16.0 / 9.0, 16.0 / 9.0), (16.0 / 9.0, 9.0 / 16.0), (9.0 / 16.0, 1.0), (4.0 / 3.0, 4.0 / 5.0)] {
            let geometry = PictureGeometry(pictureAspect: picture, canvasAspect: canvas, mode: .fill)
            for zoom in [1.0, 1.3, 2, 4.5, 8] {
                for wanted in [-5.0, -0.4, 0, 0.6, 5] {
                    let box = geometry.clamped(FrameBox(zoom: zoom, offsetX: wanted, offsetY: -wanted))
                    let size = geometry.size(zoom: box.zoom)
                    let left = 0.5 + box.offsetX - size.width / 2
                    let top = 0.5 + box.offsetY - size.height / 2
                    XCTAssertLessThanOrEqual(left, 1e-9, "gap at the left")
                    XCTAssertGreaterThanOrEqual(left + size.width, 1 - 1e-9, "gap at the right")
                    XCTAssertLessThanOrEqual(top, 1e-9, "gap at the top")
                    XCTAssertGreaterThanOrEqual(top + size.height, 1 - 1e-9, "gap at the bottom")
                }
            }
        }
    }

    func testAFittedPictureStaysInsideTheFrame() {
        let geometry = PictureGeometry(pictureAspect: 16.0 / 9.0, canvasAspect: 1, mode: .fit)
        // As wide as the canvas and shorter than it: no room sideways, some
        // room up and down.
        let box = geometry.clamped(FrameBox(zoom: 1, offsetX: 0.4, offsetY: 3))
        XCTAssertEqual(box.offsetX, 0, accuracy: 1e-9)
        XCTAssertEqual(box.offsetY, (1 - 9.0 / 16.0) / 2, accuracy: 1e-9)
        // Smaller than the canvas both ways.
        let small = geometry.clamped(FrameBox(zoom: 0.5, offsetX: 3, offsetY: -3))
        XCTAssertEqual(small.offsetX, 0.25, accuracy: 1e-9)
        XCTAssertEqual(small.offsetY, -(1 - 9.0 / 32.0) / 2, accuracy: 1e-9)
    }

    func testPinchingKeepsWhatIsUnderTheFingersInPlace() {
        // The point of the picture under the fingers before and after.
        func picturePoint(_ box: FrameBox, x: Double, y: Double) -> (Double, Double) {
            let size = same.size(zoom: box.zoom)
            return (
                (x - (0.5 + box.offsetX - size.width / 2)) / size.width,
                (y - (0.5 + box.offsetY - size.height / 2)) / size.height
            )
        }
        let before = FrameBox(zoom: 2, offsetX: 0.1, offsetY: -0.05)
        let after = same.adjusted(before, magnification: 1.5, focusX: 0.3, focusY: 0.6, dx: 0, dy: 0)
        XCTAssertEqual(after.zoom, 3, accuracy: 1e-9)
        let was = picturePoint(before, x: 0.3, y: 0.6)
        let now = picturePoint(after, x: 0.3, y: 0.6)
        XCTAssertEqual(was.0, now.0, accuracy: 1e-9)
        XCTAssertEqual(was.1, now.1, accuracy: 1e-9)
    }

    func testDraggingMovesThePictureAndStopsAtItsEdge() {
        let moved = same.adjusted(FrameBox(zoom: 2), magnification: 1, focusX: 0.5, focusY: 0.5, dx: 0.2, dy: -0.1)
        assertBox(moved, FrameBox(zoom: 2, offsetX: 0.2, offsetY: -0.1))
        let stopped = same.adjusted(FrameBox(zoom: 2), magnification: 1, focusX: 0.5, focusY: 0.5, dx: 3, dy: -3)
        assertBox(stopped, FrameBox(zoom: 2, offsetX: 0.5, offsetY: -0.5))
        // Zooming and moving in one gesture.
        let both = same.adjusted(FrameBox(zoom: 1), magnification: 2, focusX: 0.5, focusY: 0.5, dx: 0.1, dy: 0)
        assertBox(both, FrameBox(zoom: 2, offsetX: 0.1, offsetY: 0))
        // Zoom stops at its limits.
        let most = same.adjusted(FrameBox(zoom: 4), magnification: 100, focusX: 0.5, focusY: 0.5, dx: 0, dy: 0)
        XCTAssertEqual(most.zoom, ClipFraming.zoomRange.upperBound)
        let least = same.adjusted(FrameBox(zoom: 1), magnification: 0.001, focusX: 0.5, focusY: 0.5, dx: 0, dy: 0)
        XCTAssertEqual(least.zoom, ClipFraming.zoomRange.lowerBound)
    }

    func testThePartOnScreenForTheThumbnails() {
        let whole = same.visiblePart(FrameBox(zoom: 1))
        XCTAssertEqual(whole.minX, 0, accuracy: 1e-9)
        XCTAssertEqual(whole.width, 1, accuracy: 1e-9)
        let middle = same.visiblePart(FrameBox(zoom: 2))
        XCTAssertEqual(middle.minX, 0.25, accuracy: 1e-9)
        XCTAssertEqual(middle.minY, 0.25, accuracy: 1e-9)
        XCTAssertEqual(middle.width, 0.5, accuracy: 1e-9)
        XCTAssertEqual(middle.height, 0.5, accuracy: 1e-9)
        // Moved fully right, the left half of the picture's middle band shows.
        let left = same.visiblePart(FrameBox(zoom: 2, offsetX: 0.5, offsetY: 0))
        XCTAssertEqual(left.minX, 0, accuracy: 1e-9)
        XCTAssertEqual(left.width, 0.5, accuracy: 1e-9)
        // A small fitted picture is all on screen.
        let fit = PictureGeometry(pictureAspect: 16.0 / 9.0, canvasAspect: 1, mode: .fit)
        XCTAssertEqual(fit.visiblePart(FrameBox(zoom: 0.5)).height, 1, accuracy: 1e-9)
    }

    func testEveryReadyMadeMoveIsValidForEveryShape() {
        let shapes = [(16.0 / 9.0, 16.0 / 9.0), (16.0 / 9.0, 9.0 / 16.0), (9.0 / 16.0, 16.0 / 9.0), (1.0, 4.0 / 5.0), (4.0 / 3.0, 4.0 / 3.0)]
        for (picture, canvas) in shapes {
            let geometry = PictureGeometry(pictureAspect: picture, canvasAspect: canvas, mode: .fill)
            for preset in PanZoomPreset.allCases {
                let settings = preset.settings(geometry: geometry, clipSeconds: 3)
                XCTAssertEqual(geometry.clamped(settings.start), settings.start, "\(preset) start")
                XCTAssertEqual(geometry.clamped(settings.motion), settings.motion, "\(preset) motion")
                XCTAssertTrue(MotionPath(start: settings.start, motion: settings.motion).isMoving, "\(preset) should move")
            }
        }
    }

    func testReadyMadeMovesDoWhatTheirNamesSay() {
        let left = PanZoomPreset.panLeft.settings(geometry: same, clipSeconds: 3)
        // The camera goes left, so the picture slides to the right.
        XCTAssertLessThan(left.start.offsetX, left.motion.endOffsetX)
        XCTAssertEqual(left.start.zoom, left.motion.endZoom)
        let right = PanZoomPreset.panRight.settings(geometry: same, clipSeconds: 3)
        XCTAssertGreaterThan(right.start.offsetX, right.motion.endOffsetX)
        let up = PanZoomPreset.panUp.settings(geometry: same, clipSeconds: 3)
        XCTAssertLessThan(up.start.offsetY, up.motion.endOffsetY)
        let down = PanZoomPreset.panDown.settings(geometry: same, clipSeconds: 3)
        XCTAssertGreaterThan(down.start.offsetY, down.motion.endOffsetY)
        let diagonal = PanZoomPreset.diagonal.settings(geometry: same, clipSeconds: 3)
        XCTAssertNotEqual(diagonal.start.offsetX, diagonal.motion.endOffsetX)
        XCTAssertNotEqual(diagonal.start.offsetY, diagonal.motion.endOffsetY)

        let quickIn = PanZoomPreset.quickZoomIn.settings(geometry: same, clipSeconds: 3)
        XCTAssertGreaterThan(quickIn.motion.endZoom, quickIn.start.zoom)
        XCTAssertEqual(quickIn.motion.moveEnd, PanZoomPreset.quickSeconds / 3, accuracy: 1e-9)
        let quickOut = PanZoomPreset.quickZoomOut.settings(geometry: same, clipSeconds: 0.3)
        XCTAssertLessThan(quickOut.motion.endZoom, quickOut.start.zoom)
        XCTAssertEqual(quickOut.motion.moveEnd, 1, accuracy: 1e-9, "a short clip uses its whole length")
        let slow = PanZoomPreset.slowZoom.settings(geometry: same, clipSeconds: 3)
        XCTAssertEqual(slow.motion.moveEnd, 1)
        XCTAssertEqual(slow.motion.ease.easing, .easeInOut)
        let centre = PanZoomPreset.centerZoom.settings(geometry: same, clipSeconds: 3)
        assertBox(centre.start, FrameBox(zoom: 1))
        assertBox(centre.motion.end, FrameBox(zoom: 1.5))
    }

    func testPhotoVideoSizesAreEvenAndCapped() {
        XCTAssertTrue(StillMovieWriter.videoSize(forImageWidth: 640, height: 360) == (640, 360))
        XCTAssertTrue(StillMovieWriter.videoSize(forImageWidth: 641, height: 361) == (642, 362))
        let big = StillMovieWriter.videoSize(forImageWidth: 8000, height: 6000)
        XCTAssertEqual(big.width, 2160)
        XCTAssertEqual(big.height, 1620)
        let tall = StillMovieWriter.videoSize(forImageWidth: 3000, height: 9001)
        XCTAssertEqual(tall.height, 2160)
        XCTAssertEqual(tall.width % 2, 0)
    }
}

// MARK: Timeline rules

final class PanZoomTimelineTests: XCTestCase {
    private func movingTimeline(seconds: Double = 4, easing: MotionEasing = .linear) throws -> Timeline {
        var timeline = try oneClipTimeline(seconds: seconds).timeline
        var motion = ClipMotion(endZoom: 2, endOffsetX: 0.3, endOffsetY: -0.1)
        motion.ease = EasingSpan(easing: easing)
        try TimelineEditor.setPanZoom(clipID: timeline.clips[0].id, start: FrameBox(zoom: 1), motion: motion, in: &timeline)
        return timeline
    }

    func testTheMoveSpansTheClipWhateverItsLength() throws {
        for seconds in [2.0, 5, 10] {
            let timeline = try movingTimeline(seconds: seconds)
            let clip = timeline.clips[0]
            XCTAssertEqual(clip.box(atTimelineOffset: .zero).zoom, 1, accuracy: 1e-9)
            XCTAssertEqual(clip.box(atTimelineOffset: MediaTime(seconds: seconds / 2)).zoom, 1.5, accuracy: 1e-6)
            XCTAssertEqual(clip.box(atTimelineOffset: MediaTime(seconds: seconds)).zoom, 2, accuracy: 1e-9)
        }
    }

    func testChangingTheSpeedRetimesTheMove() throws {
        var timeline = try movingTimeline(seconds: 4)
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeed(clipID: id, speed: 2, in: &timeline)
        let clip = timeline.clips[0]
        XCTAssertEqual(clip.duration.seconds, 2, accuracy: 0.001)
        // Half-way through the faster clip is half-way through the move.
        XCTAssertEqual(clip.box(atTimelineOffset: MediaTime(seconds: 1)).zoom, 1.5, accuracy: 1e-6)
        XCTAssertEqual(clip.box(atTimelineOffset: MediaTime(seconds: 2)).zoom, 2, accuracy: 1e-9)
    }

    func testSplittingAnAnimatedClipKeepsItsContinuity() throws {
        for easing in MotionEasing.allCases {
            let original = try movingTimeline(seconds: 4, easing: easing)
            var timeline = original
            _ = try TimelineEditor.split(at: MediaTime(seconds: 1.5), in: &timeline)
            XCTAssertEqual(timeline.clips.count, 2)
            let whole = original.clips[0]
            for step in 0...80 {
                let time = MediaTime(seconds: Double(step) / 20)
                let expected = whole.box(atTimelineOffset: time)
                let index = time < MediaTime(seconds: 1.5) ? 0 : 1
                let offset = time - timeline.startTime(ofClipAt: index)
                assertBox(timeline.clips[index].box(atTimelineOffset: offset), expected, accuracy: 1e-6, "\(easing) at \(time.seconds)")
            }
        }
    }

    func testEachSplitSegmentHasItsOwnSettings() throws {
        var timeline = try movingTimeline(seconds: 4)
        let parts = try TimelineEditor.split(at: MediaTime(seconds: 2), in: &timeline)
        let firstBefore = timeline.clips[0]
        // Only the second segment is changed.
        try TimelineEditor.setPanZoom(clipID: parts.second, start: FrameBox(zoom: 3), motion: nil, in: &timeline)
        XCTAssertEqual(timeline.clips[0], firstBefore, "the first segment must not change")
        XCTAssertNil(timeline.clips[1].motion)
        XCTAssertEqual(timeline.clips[1].framing.zoom, 3)
        XCTAssertEqual(timeline.clips[0].box(atTimelineOffset: MediaTime(seconds: 2)).zoom, 1.5, accuracy: 1e-6)
    }

    func testSplittingALinkedClipLeavesBothHalvesStill() throws {
        var timeline = try oneClipTimeline().timeline
        try TimelineEditor.setPanZoom(clipID: timeline.clips[0].id, start: FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: 0), motion: nil, in: &timeline)
        _ = try TimelineEditor.split(at: MediaTime(seconds: 1), in: &timeline)
        for clip in timeline.clips {
            XCTAssertNil(clip.motion)
            assertBox(clip.framing.box, FrameBox(zoom: 1.5, offsetX: 0.1, offsetY: 0))
        }
    }

    func testTrimmingKeepsTheStartAndEndFramings() throws {
        var timeline = try movingTimeline(seconds: 4)
        let id = timeline.clips[0].id
        let before = timeline.clips[0]
        try TimelineEditor.trimTrailing(clipID: id, by: MediaTime(seconds: -1), mediaDuration: MediaTime(seconds: 4), in: &timeline)
        try TimelineEditor.trimLeading(clipID: id, by: MediaTime(seconds: 0.5), in: &timeline)
        let after = timeline.clips[0]
        XCTAssertLessThan(after.duration, before.duration)
        XCTAssertEqual(after.motion, before.motion)
        XCTAssertEqual(after.framing, before.framing)
        assertBox(after.box(atTimelineOffset: .zero), before.box(atTimelineOffset: .zero))
        assertBox(after.box(atTimelineOffset: after.duration), before.box(atTimelineOffset: before.duration))
    }

    func testAStillFrameHoldsTheFramingOfItsMoment() throws {
        var timeline = try movingTimeline(seconds: 4)
        let stillID = try TimelineEditor.freezeFrame(at: MediaTime(seconds: 2), in: &timeline)
        let still = try XCTUnwrap(timeline.clips.first { $0.id == stillID })
        XCTAssertNil(still.motion)
        XCTAssertEqual(still.framing.zoom, 1.5, accuracy: 1e-6)
        XCTAssertEqual(still.framing.offsetX, 0.15, accuracy: 1e-6)
    }

    func testDuplicatingCopiesTheMove() throws {
        var timeline = try movingTimeline()
        let copyID = try TimelineEditor.duplicate(clipID: timeline.clips[0].id, in: &timeline)
        let copy = try XCTUnwrap(timeline.clips.first { $0.id == copyID })
        XCTAssertEqual(copy.motion, timeline.clips[0].motion)
        XCTAssertEqual(copy.framing, timeline.clips[0].framing)
    }

    func testAPhotoClipIsAStillThatCanBeSplit() throws {
        let media = video(1, name: "photo")
        var timeline = Timeline()
        let clip = TimelineEditor.makePhotoClip(for: media)
        try TimelineEditor.append(clip, to: &timeline)
        XCTAssertTrue(timeline.clips[0].isFreezeFrame)
        XCTAssertEqual(timeline.clips[0].duration, Clip.defaultPhoto)
        try TimelineEditor.setPanZoom(
            clipID: clip.id, start: FrameBox(zoom: 1), motion: ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0), in: &timeline
        )
        _ = try TimelineEditor.split(at: MediaTime(seconds: 1), in: &timeline)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].box(atTimelineOffset: MediaTime(seconds: 1)).zoom, 1.25, accuracy: 1e-6)
        XCTAssertEqual(timeline.clips[1].framing.zoom, 1.25, accuracy: 1e-6)
        XCTAssertEqual(timeline.clips[1].motion?.endZoom ?? 0, 2, accuracy: 1e-9)
    }

    // MARK: Saving

    func testAMoveSavedByAnOlderVersionStillOpens() throws {
        let old = Data(#"{"endZoom":1.6,"endOffsetX":0.2,"endOffsetY":-0.1}"#.utf8)
        let motion = try JSONDecoder().decode(ClipMotion.self, from: old)
        XCTAssertEqual(motion.endZoom, 1.6)
        XCTAssertEqual(motion.endOffsetX, 0.2)
        XCTAssertEqual(motion.ease, EasingSpan())
        XCTAssertEqual(motion.moveStart, 0)
        XCTAssertEqual(motion.moveEnd, 1)
        XCTAssertTrue(motion.keyframes.isEmpty)
        // It plays as it always did: steadily, over the whole clip.
        let path = MotionPath(start: FrameBox(zoom: 1), motion: motion)
        XCTAssertEqual(path.box(at: 0.5).zoom, 1.3, accuracy: 1e-9)
    }

    func testAProjectSavedInTheOldFormatKeepsItsMove() throws {
        let media = video(4)
        var project = Project(name: "Old", canvas: .landscape16x9, frameRate: 30)
        project.media = [media]
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        project.timeline.clips[0].motion = ClipMotion(endZoom: 1.8, endOffsetX: 0.1, endOffsetY: 0)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(project)) as? [String: Any])
        json["formatVersion"] = 6
        var saved = try XCTUnwrap(json["timeline"] as? [String: Any])
        var tracks = try XCTUnwrap(saved["tracks"] as? [[String: Any]])
        var clips = try XCTUnwrap(tracks[0]["clips"] as? [[String: Any]])
        var motion = try XCTUnwrap(clips[0]["motion"] as? [String: Any])
        XCTAssertNotNil(motion.removeValue(forKey: "ease"))
        XCTAssertNotNil(motion.removeValue(forKey: "moveStart"))
        XCTAssertNotNil(motion.removeValue(forKey: "moveEnd"))
        XCTAssertNotNil(motion.removeValue(forKey: "keyframes"))
        clips[0]["motion"] = motion
        tracks[0]["clips"] = clips
        saved["tracks"] = tracks
        json["timeline"] = saved

        let loaded = try JSONDecoder().decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(loaded.timeline.clips[0].motion, project.timeline.clips[0].motion)
    }

    func testEverySettingIsSavedAndReadBack() throws {
        let media = video(4)
        var project = Project(name: "New", canvas: .portrait9x16, frameRate: 30)
        project.media = [media]
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        var motion = ClipMotion(endZoom: 2.5, endOffsetX: -0.3, endOffsetY: 0.2)
        motion.ease = EasingSpan(easing: .easeOut, from: 0.2, to: 0.9)
        motion.moveStart = 0.1
        motion.moveEnd = 0.8
        motion.keyframes = [
            MotionKeyframe(position: 0.4, box: FrameBox(zoom: 3, offsetX: 0.5, offsetY: -0.5), ease: EasingSpan(easing: .easeInOut)),
        ]
        try TimelineEditor.setPanZoom(
            clipID: project.timeline.clips[0].id, start: FrameBox(zoom: 1.2, offsetX: 0.05, offsetY: 0), motion: motion, in: &project.timeline
        )
        let loaded = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        XCTAssertEqual(loaded.timeline, project.timeline)
        XCTAssertEqual(loaded.timeline.clips[0].motion, motion)
        XCTAssertEqual(Project.currentFormatVersion, 7)
    }
}

// MARK: Placement in the frame

final class PanZoomPlacementTests: XCTestCase {
    /// Zoom and shift enter a placement in a straight line, so blending the
    /// placements of two positions must equal placing the blended position.
    /// The renderer relies on it.
    func testBlendedPlacementsEqualThePlacementOfTheBlend() {
        let natural = CGSize(width: 1920, height: 1080)
        for render in [CGSize(width: 1280, height: 720), CGSize(width: 1080, height: 1920), CGSize(width: 1080, height: 1080)] {
            for mode in [ClipFraming.Mode.fit, .fill] {
                var framing = ClipFraming()
                framing.mode = mode
                framing.quarterTurns = 1
                framing.isMirrored = true
                var motion = ClipMotion(endZoom: 2.6, endOffsetX: 0.3, endOffsetY: -0.2)
                motion.ease = EasingSpan(easing: .easeInOut)
                motion.keyframes = [MotionKeyframe(position: 0.4, box: FrameBox(zoom: 1.4, offsetX: -0.2, offsetY: 0.1))]
                let path = MotionPath(start: FrameBox(zoom: 1.1, offsetX: 0.05, offsetY: 0), motion: motion)
                func placement(_ box: FrameBox) -> CGAffineTransform {
                    var placed = framing
                    placed.box = box
                    return CompositionBuilder.placementTransform(
                        naturalSize: natural, preferredTransform: .identity, renderSize: render, framing: placed
                    )
                }
                var layer = FrameLayer(trackID: 1, transform: placement(path.stops[0].box), look: ClipLook())
                layer.start = CMTime(seconds: 10, preferredTimescale: 600)
                layer.duration = CMTime(seconds: 4, preferredTimescale: 600)
                layer.setMove(path, placements: path.stops.map { placement($0.box) })
                for step in 0...40 {
                    let progress = Double(step) / 40
                    let got = layer.placement(at: CMTime(seconds: 10 + 4 * progress, preferredTimescale: 600))
                    let expected = placement(path.box(at: progress))
                    XCTAssertEqual(got.a, expected.a, accuracy: 1e-6)
                    XCTAssertEqual(got.b, expected.b, accuracy: 1e-6)
                    XCTAssertEqual(got.c, expected.c, accuracy: 1e-6)
                    XCTAssertEqual(got.d, expected.d, accuracy: 1e-6)
                    XCTAssertEqual(got.tx, expected.tx, accuracy: 1e-3)
                    XCTAssertEqual(got.ty, expected.ty, accuracy: 1e-3)
                }
            }
        }
    }

    func testALayerWithoutAMoveStaysPut() {
        var layer = FrameLayer(trackID: 1, transform: CGAffineTransform(scaleX: 2, y: 2), look: ClipLook())
        layer.start = .zero
        layer.duration = CMTime(seconds: 2, preferredTimescale: 600)
        XCTAssertEqual(layer.placement(at: CMTime(seconds: 1, preferredTimescale: 600)), CGAffineTransform(scaleX: 2, y: 2))
    }

    /// How long the placement of one frame takes to work out. The renderer
    /// does this once per clip per frame.
    func testWorkingOutAFramePlacementIsQuick() {
        var motion = ClipMotion(endZoom: 2, endOffsetX: 0.2, endOffsetY: 0)
        motion.keyframes = (1...6).map {
            MotionKeyframe(position: Double($0) / 7, box: FrameBox(zoom: 1 + Double($0) / 4), ease: EasingSpan(easing: .easeInOut))
        }
        let path = MotionPath(start: FrameBox(), motion: motion)
        var layer = FrameLayer(trackID: 1, transform: .identity, look: ClipLook())
        layer.start = .zero
        layer.duration = CMTime(seconds: 10, preferredTimescale: 600)
        layer.setMove(path, placements: path.stops.map { CGAffineTransform(scaleX: CGFloat($0.box.zoom), y: CGFloat($0.box.zoom)) })
        let count = 20_000
        let began = Date()
        var sum: CGFloat = 0
        for index in 0..<count {
            sum += layer.placement(at: CMTime(value: CMTimeValue(index % 6000), timescale: 600)).a
        }
        let elapsed = Date().timeIntervalSince(began)
        XCTAssertGreaterThan(sum, 0)
        print(String(format: "PERF|working out where one Pan & Zoom frame goes|%.3f|microseconds (average of %d)", elapsed / Double(count) * 1_000_000, count))
        XCTAssertLessThan(elapsed, 2, "placing a frame should take microseconds")
    }
}

// MARK: The editor's Pan & Zoom session

@MainActor
final class PanZoomSessionTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("panzoom-session-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// An editor with `count` four-second clips; the first is selected.
    private func makeModel(clips count: Int = 1) throws -> EditorViewModel {
        var project = try store.create(name: "Session", canvas: .landscape16x9, frameRate: 30)
        for index in 0..<count {
            let media = video(4, name: "clip \(index)")
            project.media.append(media)
            try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        }
        // Fill, as wide as the canvas: the picture just covers it at 100%.
        for index in project.timeline.clips.indices {
            project.timeline.clips[index].framing.mode = .fill
        }
        let model = EditorViewModel(project: project, store: store)
        model.selection = .clip(project.timeline.clips[0].id)
        return model
    }

    private func clip(_ model: EditorViewModel, _ index: Int = 0) -> Clip {
        model.project.timeline.clips[index]
    }

    func testOpeningShowsTheStartPositionAtTheClipsFirstFrame() throws {
        let model = try makeModel()
        model.scrub(to: MediaTime(seconds: 2))
        XCTAssertTrue(model.canPanZoomSelection)
        model.beginPanZoom()
        XCTAssertEqual(model.panZoom?.target, .start)
        XCTAssertEqual(model.playhead, .zero)
        model.selectPanZoomTarget(.end)
        XCTAssertEqual(model.panZoom?.target, .end)
        // The last frame that is drawn, not the moment after the clip.
        XCTAssertEqual(model.playhead.seconds, 4 - 1.0 / 30, accuracy: 0.001)
        model.selectPanZoomTarget(.start)
        XCTAssertEqual(model.playhead, .zero)
    }

    func testLinkedPositionsShareOneFraming() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(2)
        // Linked: changing the End changes the one framing of the clip.
        XCTAssertNil(clip(model).motion)
        XCTAssertEqual(clip(model).framing.zoom, 2, accuracy: 1e-9)
        XCTAssertEqual(model.panZoomBox(.start, of: clip(model)).zoom, 2, accuracy: 1e-9)
        XCTAssertEqual(model.panZoomBox(.end, of: clip(model)).zoom, 2, accuracy: 1e-9)
    }

    func testUnlinkedPositionsAreSetSeparately() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.setPanZoomLinked(false)
        XCTAssertNotNil(clip(model).motion)
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(2)
        XCTAssertEqual(clip(model).framing.zoom, 1, accuracy: 1e-9)
        XCTAssertEqual(clip(model).motion?.endZoom ?? 0, 2, accuracy: 1e-9)
        // Half-way through the clip the picture is half-way there.
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 2)).zoom, 1.5, accuracy: 1e-6)

        // Linking again from the End keeps the End's framing for the clip.
        model.setPanZoomLinked(true)
        XCTAssertNil(clip(model).motion)
        XCTAssertEqual(clip(model).framing.zoom, 2, accuracy: 1e-9)
    }

    func testPinchAndDragOnThePreviewFrameTheClip() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.beginPanZoomGesture()
        model.updatePanZoomGesture(magnification: 1.5, focusX: 0.5, focusY: 0.5, dx: 0, dy: 0)
        // The gesture reports its total so far, so a later report replaces
        // the earlier one instead of adding to it.
        model.updatePanZoomGesture(magnification: 2, focusX: 0.5, focusY: 0.5, dx: 0.1, dy: -0.2)
        model.endPanZoomGesture()
        assertBox(clip(model).framing.box, FrameBox(zoom: 2, offsetX: 0.1, offsetY: -0.2))

        // A drag that would uncover the edge stops at it.
        model.beginPanZoomGesture()
        model.updatePanZoomGesture(magnification: 1, focusX: 0.5, focusY: 0.5, dx: 5, dy: 0)
        model.endPanZoomGesture()
        XCTAssertEqual(clip(model).framing.offsetX, 0.5, accuracy: 1e-9)

        // Pinching at a corner zooms towards that corner.
        model.resetPanZoom(.all)
        model.beginPanZoomGesture()
        model.updatePanZoomGesture(magnification: 2, focusX: 0, focusY: 0, dx: 0, dy: 0)
        model.endPanZoomGesture()
        assertBox(clip(model).framing.box, FrameBox(zoom: 2, offsetX: 0.5, offsetY: 0.5))
    }

    func testApplyIsOneUndoStep() throws {
        let model = try makeModel()
        XCTAssertFalse(model.canUndo)
        model.beginPanZoom()
        model.setPanZoomLinked(false)
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(2)
        model.applyPanZoomPreset(.panLeft)
        model.applyPanZoom()
        XCTAssertNil(model.panZoom)
        XCTAssertNotNil(clip(model).motion)
        XCTAssertTrue(model.canUndo)
        model.undo()
        XCTAssertNil(clip(model).motion)
        XCTAssertEqual(clip(model).framing.zoom, 1)
        XCTAssertFalse(model.canUndo)
        model.redo()
        XCTAssertNotNil(clip(model).motion)
    }

    func testCancelPutsEverythingBack() throws {
        let model = try makeModel()
        let before = model.project.timeline
        model.beginPanZoom()
        model.applyPanZoomPreset(.diagonal)
        model.setPanZoomEasing(.easeOut)
        XCTAssertNotEqual(model.project.timeline, before)
        model.cancelPanZoom()
        XCTAssertNil(model.panZoom)
        XCTAssertEqual(model.project.timeline, before)
        XCTAssertFalse(model.canUndo)
    }

    func testUndoAndRedoStepThroughTheChangesWhileThePanelIsOpen() throws {
        let model = try makeModel()
        model.beginPanZoom()
        XCTAssertFalse(model.canUndo)
        model.setPanZoomZoom(2)
        model.setPanZoomZoom(3)
        XCTAssertEqual(clip(model).framing.zoom, 3, accuracy: 1e-9)
        model.undo()
        XCTAssertEqual(clip(model).framing.zoom, 2, accuracy: 1e-9)
        XCTAssertNotNil(model.panZoom, "Undo must not close the panel")
        model.undo()
        XCTAssertEqual(clip(model).framing.zoom, 1, accuracy: 1e-9)
        XCTAssertFalse(model.canUndo)
        model.redo()
        model.redo()
        XCTAssertEqual(clip(model).framing.zoom, 3, accuracy: 1e-9)
        XCTAssertFalse(model.canRedo)

        // One movement of a slider is one step.
        model.beginPanZoomStroke()
        model.setPanZoomZoom(3.5)
        model.setPanZoomZoom(4)
        model.setPanZoomZoom(4.5)
        model.endPanZoomStroke()
        model.undo()
        XCTAssertEqual(clip(model).framing.zoom, 3, accuracy: 1e-9)
    }

    func testResets() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.setPanZoomLinked(false)
        model.setPanZoomZoom(2)
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(3)
        model.resetPanZoom(.start)
        XCTAssertEqual(clip(model).framing.zoom, 1, accuracy: 1e-9)
        XCTAssertEqual(clip(model).motion?.endZoom ?? 0, 3, accuracy: 1e-9)
        model.resetPanZoom(.end)
        XCTAssertEqual(clip(model).motion?.endZoom ?? 0, 1, accuracy: 1e-9)
        model.setPanZoomZoom(2.5)
        model.resetPanZoom(.all)
        XCTAssertNil(clip(model).motion)
        assertBox(clip(model).framing.box, FrameBox())
        XCTAssertEqual(model.panZoom?.target, .start)
    }

    func testSwapReverseEasingAndTiming() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.setPanZoomLinked(false)
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(2)
        model.setPanZoomEasing(.easeIn)
        XCTAssertEqual(model.panZoomEasing(of: clip(model), target: .start), .easeIn)
        model.setPanZoomWindow(start: 0.25, end: 0.75)
        XCTAssertEqual(clip(model).motion?.moveStart ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertEqual(clip(model).motion?.moveEnd ?? 0, 0.75, accuracy: 1e-9)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 0.5)).zoom, 1, accuracy: 1e-9)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 3.5)).zoom, 2, accuracy: 1e-9)

        let before = clip(model)
        model.swapPanZoomEnds()
        XCTAssertEqual(clip(model).framing.zoom, 2, accuracy: 1e-9)
        XCTAssertEqual(clip(model).motion?.endZoom ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(clip(model).motion?.moveStart ?? 0, 0.25, accuracy: 1e-9, "swapping keeps the timing")
        model.swapPanZoomEnds()
        XCTAssertEqual(clip(model).motion, before.motion)

        model.reversePanZoom()
        for step in 0...20 {
            let seconds = Double(step) / 5
            assertBox(
                clip(model).box(atTimelineOffset: MediaTime(seconds: seconds)),
                before.box(atTimelineOffset: MediaTime(seconds: 4 - seconds)), accuracy: 1e-6
            )
        }
    }

    func testCopyAndPasteBetweenClips() throws {
        let model = try makeModel(clips: 2)
        model.beginPanZoom()
        model.applyPanZoomPreset(.centerZoom)
        model.copyPanZoom()
        model.applyPanZoom()
        let copied = clip(model, 0)

        model.selection = .clip(clip(model, 1).id)
        model.beginPanZoom()
        XCTAssertNotNil(model.copiedPanZoom)
        model.pastePanZoom()
        model.applyPanZoom()
        XCTAssertEqual(clip(model, 1).motion, copied.motion)
        XCTAssertEqual(clip(model, 1).framing.box, copied.framing.box)
        XCTAssertEqual(clip(model, 0), copied, "pasting must not change the clip it was copied from")
    }

    func testExtraPositions() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.setPanZoomLinked(false)
        model.selectPanZoomTarget(.end)
        model.setPanZoomZoom(2)

        // A position added half-way holds the framing already there.
        model.scrub(to: MediaTime(seconds: 2))
        model.addPanZoomKeyframe()
        XCTAssertEqual(model.panZoom?.target, .keyframe(0))
        XCTAssertEqual(clip(model).motion?.keyframes.count, 1)
        XCTAssertEqual(clip(model).motion?.keyframes.first?.position ?? 0, 0.5, accuracy: 1e-6)
        XCTAssertEqual(clip(model).motion?.keyframes.first?.box.zoom ?? 0, 1.5, accuracy: 1e-6)

        // Changing it bends the move.
        model.setPanZoomZoom(3)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 2)).zoom, 3, accuracy: 1e-6)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 1)).zoom, 2, accuracy: 1e-6)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 4)).zoom, 2, accuracy: 1e-6)

        // Moving it to another moment.
        model.setPanZoomKeyframePosition(0.25)
        XCTAssertEqual(clip(model).motion?.keyframes.first?.position ?? 0, 0.25, accuracy: 1e-9)
        XCTAssertEqual(model.playhead.seconds, 1, accuracy: 0.001)

        // A copy sits half-way to the End and holds the picture still.
        model.duplicatePanZoomKeyframe()
        XCTAssertEqual(clip(model).motion?.keyframes.count, 2)
        XCTAssertEqual(model.panZoom?.target, .keyframe(1))
        XCTAssertEqual(clip(model).motion?.keyframes.last?.position ?? 0, 0.625, accuracy: 1e-9)
        XCTAssertEqual(clip(model).box(atTimelineOffset: MediaTime(seconds: 1.8)).zoom, 3, accuracy: 1e-6)

        model.removePanZoomKeyframe()
        XCTAssertEqual(clip(model).motion?.keyframes.count, 1)
        XCTAssertEqual(model.panZoom?.target, .start)

        // No second position at the same moment.
        model.scrub(to: MediaTime(seconds: 1))
        model.addPanZoomKeyframe()
        XCTAssertEqual(clip(model).motion?.keyframes.count, 1)
        XCTAssertNotNil(model.errorMessage)
    }

    func testSplittingAfterApplyKeepsEachSegmentsSettingsApart() throws {
        let model = try makeModel()
        model.beginPanZoom()
        model.applyPanZoomPreset(.centerZoom)
        model.applyPanZoom()
        let whole = clip(model)

        model.scrub(to: MediaTime(seconds: 2))
        model.splitAtPlayhead()
        XCTAssertEqual(model.project.timeline.clips.count, 2)
        XCTAssertEqual(clip(model, 1).framing.zoom, whole.box(atTimelineOffset: MediaTime(seconds: 2)).zoom, accuracy: 1e-6)

        // Only the second segment is changed.
        let first = clip(model, 0)
        model.selection = .clip(clip(model, 1).id)
        model.beginPanZoom()
        model.resetPanZoom(.all)
        model.applyPanZoom()
        XCTAssertEqual(clip(model, 0), first)
        XCTAssertNil(clip(model, 1).motion)
    }

    func testALockedRowCannotBeFramed() throws {
        let model = try makeModel()
        let id = clip(model).id
        model.setRowLocked(true, .main)
        model.selection = .clip(id)
        XCTAssertFalse(model.canPanZoomSelection)
        model.beginPanZoom()
        XCTAssertNil(model.panZoom)
        XCTAssertNotNil(model.errorMessage)
    }
}

// MARK: Exported files

/// Exports real files with Pan & Zoom and measures the picture in them.
/// The source has a white box in its middle, a fifth of its width and
/// height, so the box's width in the exported frame gives the zoom and its
/// middle gives the shift. Runs only on a Mac or macOS build machine.
@MainActor
final class PanZoomExportTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("panzoom-export-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    // MARK: Helpers

    private func pattern(width: Int, height: Int) throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.08, green: 0.20, blue: 0.55, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.30, green: 0.45, blue: 0.80, alpha: 1).setFill()
            for step in 1..<8 {
                context.fill(CGRect(x: size.width * CGFloat(step) / 8 - 1, y: 0, width: 2, height: size.height))
                context.fill(CGRect(x: 0, y: size.height * CGFloat(step) / 8 - 1, width: size.width, height: 2))
            }
            let corner = CGSize(width: size.width * 0.12, height: size.height * 0.12)
            let corners: [(UIColor, CGPoint)] = [
                (UIColor(red: 0.85, green: 0.15, blue: 0.15, alpha: 1), CGPoint(x: 0, y: 0)),
                (UIColor(red: 0.15, green: 0.70, blue: 0.25, alpha: 1), CGPoint(x: size.width - corner.width, y: 0)),
                (UIColor(red: 0.90, green: 0.75, blue: 0.10, alpha: 1), CGPoint(x: 0, y: size.height - corner.height)),
                (UIColor(red: 0.60, green: 0.20, blue: 0.75, alpha: 1), CGPoint(x: size.width - corner.width, y: size.height - corner.height)),
            ]
            for (colour, origin) in corners {
                colour.setFill()
                context.fill(CGRect(origin: origin, size: corner))
            }
            UIColor.white.setFill()
            context.fill(CGRect(x: size.width * 0.4, y: size.height * 0.4, width: size.width * 0.2, height: size.height * 0.2))
        }
        return try XCTUnwrap(image.cgImage)
    }

    /// A video of the pattern, imported into the project.
    private func importPattern(
        _ name: String, width: Int = 640, height: Int = 360, seconds: Double = 2, into project: inout Project
    ) async throws -> MediaItem {
        let source = root.appendingPathComponent("\(name)-\(UUID().uuidString).mov")
        try await StillMovieWriter.write(image: try pattern(width: width, height: height), to: source, seconds: seconds)
        let media = try await MediaImporter.importVideo(
            at: source, originalName: name, into: store.mediaDirectory(for: project.id)
        )
        project.media.append(media)
        return media
    }

    /// Adds a clip of `media` with this Start position and motion, in Fill.
    @discardableResult
    private func addClip(
        of media: MediaItem, start: FrameBox, motion: ClipMotion?, mode: ClipFraming.Mode = .fill, to project: inout Project
    ) throws -> UUID {
        var clip = TimelineEditor.makeClip(for: media)
        clip.framing.mode = mode
        try TimelineEditor.append(clip, to: &project.timeline)
        try TimelineEditor.setPanZoom(clipID: clip.id, start: start, motion: motion, in: &project.timeline)
        return clip.id
    }

    private func export(_ project: Project, resolution: ExportResolution = .p720) async throws -> URL {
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

    private struct Frame {
        let width: Int
        let height: Int
        let data: [UInt8]

        func colour(x: Double, y: Double) -> (red: Int, green: Int, blue: Int) {
            let column = min(max(Int(x * Double(width)), 0), width - 1)
            let row = min(max(Int(y * Double(height)), 0), height - 1)
            let offset = (row * width + column) * 4
            return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
        }

        func isBlack(x: Double, y: Double) -> Bool {
            let pixel = colour(x: x, y: y)
            return pixel.red + pixel.green + pixel.blue < 60
        }

        /// Where the white box lies along the row at `y`: its left and
        /// right edges as fractions of the width.
        func whiteRun(y: Double = 0.5) -> (start: Double, end: Double)? {
            let row = min(max(Int(y * Double(height)), 0), height - 1)
            var first: Int?
            var last: Int?
            for column in 0..<width {
                let offset = (row * width + column) * 4
                if data[offset] > 170, data[offset + 1] > 170, data[offset + 2] > 170 {
                    if first == nil { first = column }
                    last = column
                }
            }
            guard let first, let last else { return nil }
            return (Double(first) / Double(width), Double(last + 1) / Double(width))
        }
    }

    private func readFrame(of url: URL, atSeconds seconds: Double) async throws -> Frame {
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

    /// Checks the zoom (and, if given, the shift across) of the picture in
    /// the exported file at one moment.
    private func assertPicture(
        in url: URL, atSeconds seconds: Double, zoom: Double, offsetX: Double? = nil, _ what: String,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let frame = try await readFrame(of: url, atSeconds: seconds)
        guard let run = frame.whiteRun() else {
            XCTFail("no white box found at \(seconds) s (\(what))", file: file, line: line)
            return
        }
        // The box is a fifth of the picture's width.
        XCTAssertEqual((run.end - run.start) / 0.2, zoom, accuracy: 0.06, "zoom at \(seconds) s: \(what)", file: file, line: line)
        if let offsetX {
            XCTAssertEqual((run.start + run.end) / 2 - 0.5, offsetX, accuracy: 0.012, "shift at \(seconds) s: \(what)", file: file, line: line)
        }
    }

    private func zoomTo(_ zoom: Double, easing: MotionEasing = .linear) -> ClipMotion {
        var motion = ClipMotion(endZoom: zoom, endOffsetX: 0, endOffsetY: 0)
        motion.ease = EasingSpan(easing: easing)
        return motion
    }

    // MARK: Tests

    /// Zoom in, zoom out, linked framing, a pan, and a split segment edited
    /// on its own, in one exported video. A copy is kept as the
    /// demonstration video.
    func testZoomInZoomOutLinkedPanAndSplitSegmentInTheExport() async throws {
        var project = try store.create(name: "Pan and zoom", canvas: .landscape16x9, frameRate: 30)
        let media = try await importPattern("pattern", into: &project)

        // 0–2 s: zoom in, 100% to 200%.
        try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2), to: &project)
        // 2–4 s: zoom out, 200% to 100%.
        try addClip(of: media, start: FrameBox(zoom: 2), motion: zoomTo(1), to: &project)
        // 4–6 s: linked, a still framing at 150%.
        try addClip(of: media, start: FrameBox(zoom: 1.5), motion: nil, to: &project)
        // 6–8 s: a pan at 150%, from one side to the other.
        try addClip(
            of: media, start: FrameBox(zoom: 1.5, offsetX: -0.25, offsetY: 0),
            motion: ClipMotion(endZoom: 1.5, endOffsetX: 0.25, endOffsetY: 0), to: &project
        )
        // 8–10 s: a zoom in, cut in the middle; only the second segment is
        // then reset, so the first keeps its half of the move.
        try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2), to: &project)
        let parts = try TimelineEditor.split(at: MediaTime(seconds: 9), in: &project.timeline)
        try TimelineEditor.setPanZoom(clipID: parts.second, start: FrameBox(zoom: 1), motion: nil, in: &project.timeline)
        XCTAssertEqual(project.timeline.duration.seconds, 10, accuracy: 0.001)

        let url = try await export(project, resolution: .p1080)
        SampleExports.keep(url, as: "pan-zoom-demo")

        try await assertPicture(in: url, atSeconds: 0.1, zoom: 1.05, offsetX: 0, "zoom in, start")
        try await assertPicture(in: url, atSeconds: 1.0, zoom: 1.5, offsetX: 0, "zoom in, middle")
        try await assertPicture(in: url, atSeconds: 1.9, zoom: 1.95, offsetX: 0, "zoom in, end")

        try await assertPicture(in: url, atSeconds: 2.1, zoom: 1.95, offsetX: 0, "zoom out, start")
        try await assertPicture(in: url, atSeconds: 3.0, zoom: 1.5, offsetX: 0, "zoom out, middle")
        try await assertPicture(in: url, atSeconds: 3.9, zoom: 1.05, offsetX: 0, "zoom out, end")

        try await assertPicture(in: url, atSeconds: 4.1, zoom: 1.5, offsetX: 0, "linked, start")
        try await assertPicture(in: url, atSeconds: 5.0, zoom: 1.5, offsetX: 0, "linked, middle")
        try await assertPicture(in: url, atSeconds: 5.9, zoom: 1.5, offsetX: 0, "linked, end")

        try await assertPicture(in: url, atSeconds: 6.1, zoom: 1.5, offsetX: -0.225, "pan, start")
        try await assertPicture(in: url, atSeconds: 7.0, zoom: 1.5, offsetX: 0, "pan, middle")
        try await assertPicture(in: url, atSeconds: 7.9, zoom: 1.5, offsetX: 0.225, "pan, end")

        try await assertPicture(in: url, atSeconds: 8.1, zoom: 1.05, offsetX: 0, "first segment, start")
        try await assertPicture(in: url, atSeconds: 8.9, zoom: 1.45, offsetX: 0, "first segment keeps its move")
        try await assertPicture(in: url, atSeconds: 9.1, zoom: 1, offsetX: 0, "second segment was reset")
        try await assertPicture(in: url, atSeconds: 9.9, zoom: 1, offsetX: 0, "second segment stays still")

        // Fill mode: the picture covers the frame at every moment.
        for seconds in [0.1, 1.0, 3.0, 5.0, 6.1, 7.9, 9.5] {
            let frame = try await readFrame(of: url, atSeconds: seconds)
            for (x, y) in [(0.01, 0.02), (0.99, 0.02), (0.01, 0.98), (0.99, 0.98)] {
                XCTAssertFalse(frame.isBlack(x: x, y: y), "a black edge at \(seconds) s, corner \(x), \(y)")
            }
        }

        // The sound and picture lengths are untouched by the moves.
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(duration, 10, accuracy: 0.1)
    }

    /// Speed, extra positions, easing, a move over part of the clip, a cut
    /// through an eased move, a clip played backwards and a photo.
    func testTimingEasingKeyframesSpeedAndAPhotoInTheExport() async throws {
        var project = try store.create(name: "Timing", canvas: .landscape16x9, frameRate: 30)
        let media = try await importPattern("pattern", into: &project)

        // 0–1 s: a two-second clip at double speed. The move takes its one second.
        let fast = try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2), to: &project)
        try TimelineEditor.setSpeed(clipID: fast, speed: 2, in: &project.timeline)

        // 1–3 s: 100% → 200% at the middle → 100%.
        var keyed = zoomTo(1)
        keyed.keyframes = [MotionKeyframe(position: 0.5, box: FrameBox(zoom: 2))]
        try addClip(of: media, start: FrameBox(zoom: 1), motion: keyed, to: &project)

        // 3–5 s: a slow start.
        try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2, easing: .easeIn), to: &project)

        // 5–7 s: the move takes only the second half of the clip.
        var late = zoomTo(2)
        late.moveStart = 0.5
        try addClip(of: media, start: FrameBox(zoom: 1), motion: late, to: &project)

        // 7–9 s: an eased move, cut in the middle and otherwise left alone.
        try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2, easing: .easeInOut), to: &project)
        _ = try TimelineEditor.split(at: MediaTime(seconds: 8), in: &project.timeline)

        // 9–11 s: a clip played backwards still moves forwards in time.
        let backwards = try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2), to: &project)
        try TimelineEditor.applyReverse(clipID: backwards, reversed: media, in: &project.timeline)

        // 11–15 s: a photo on the main row, four seconds long.
        let pngURL = root.appendingPathComponent("photo.png")
        try XCTUnwrap(UIImage(cgImage: try pattern(width: 800, height: 450)).pngData()).write(to: pngURL)
        let movieURL = root.appendingPathComponent("photo.mov")
        try await StillMovieWriter.write(imageAt: pngURL, to: movieURL)
        let photo = try await MediaImporter.importVideo(
            at: movieURL, originalName: "Photo", into: store.mediaDirectory(for: project.id)
        )
        project.media.append(photo)
        XCTAssertEqual(Double(photo.pixelWidth) / Double(photo.pixelHeight), 16.0 / 9.0, accuracy: 0.01)
        XCTAssertEqual(photo.pixelWidth % 2, 0)
        var photoClip = TimelineEditor.makePhotoClip(for: photo)
        photoClip.framing.mode = .fill
        try TimelineEditor.append(photoClip, to: &project.timeline)
        try TimelineEditor.setPanZoom(clipID: photoClip.id, start: FrameBox(zoom: 1), motion: zoomTo(2), in: &project.timeline)
        XCTAssertEqual(project.timeline.duration.seconds, 15, accuracy: 0.001)

        let url = try await export(project)
        SampleExports.keep(url, as: "pan-zoom-timing")

        try await assertPicture(in: url, atSeconds: 0.5, zoom: 1.5, "double speed, half-way")
        try await assertPicture(in: url, atSeconds: 0.9, zoom: 1.9, "double speed, near the end")

        try await assertPicture(in: url, atSeconds: 1.5, zoom: 1.5, "on the way to the extra position")
        try await assertPicture(in: url, atSeconds: 2.0, zoom: 2, "at the extra position")
        try await assertPicture(in: url, atSeconds: 2.5, zoom: 1.5, "on the way back")

        try await assertPicture(in: url, atSeconds: 4.0, zoom: 1.25, "slow start, half-way in time")

        try await assertPicture(in: url, atSeconds: 5.5, zoom: 1, "before the move begins")
        try await assertPicture(in: url, atSeconds: 6.5, zoom: 1.5, "half-way through the late move")

        // Either side of the cut the picture is where the uncut move had it.
        let ease = MotionEasing.easeInOut
        try await assertPicture(in: url, atSeconds: 7.9, zoom: 1 + ease.value(0.45), "just before the cut")
        try await assertPicture(in: url, atSeconds: 8.1, zoom: 1 + ease.value(0.55), "just after the cut")
        // Frame by frame across the cut there is no jump.
        var previous: Double?
        for frameIndex in 234...246 {
            let frame = try await readFrame(of: url, atSeconds: Double(frameIndex) / 30 + 0.001)
            let run = try XCTUnwrap(frame.whiteRun(), "no white box in frame \(frameIndex)")
            let width = run.end - run.start
            if let previous {
                XCTAssertEqual(width, previous, accuracy: 0.012, "a jump at frame \(frameIndex)")
                XCTAssertGreaterThanOrEqual(width, previous - 0.002, "the zoom went backwards at frame \(frameIndex)")
            }
            previous = width
        }

        try await assertPicture(in: url, atSeconds: 10.0, zoom: 1.5, "played backwards, half-way")

        try await assertPicture(in: url, atSeconds: 11.2, zoom: 1.05, "photo, start")
        try await assertPicture(in: url, atSeconds: 13.0, zoom: 1.5, "photo, half-way")
        try await assertPicture(in: url, atSeconds: 14.8, zoom: 1.95, "photo, end")
    }

    /// Every canvas shape, with landscape and portrait sources, in Fill: a
    /// ready-made pan never uncovers an edge.
    func testAPanNeverShowsAnEdgeInAnyCanvasShape() async throws {
        let cases: [(CanvasPreset, Int, Int, PanZoomPreset)] = [
            (.portrait9x16, 640, 360, .panLeft),
            (.square1x1, 640, 360, .diagonal),
            (.portrait4x5, 360, 640, .panUp),
            (.landscape4x3, 640, 360, .panRight),
            (.landscape16x9, 360, 640, .panDown),
        ]
        for (canvas, width, height, preset) in cases {
            var project = try store.create(name: "Shape \(canvas.rawValue)", canvas: canvas, frameRate: 30)
            let media = try await importPattern("pattern", width: width, height: height, into: &project)
            var framing = ClipFraming()
            framing.mode = .fill
            let geometry = PictureGeometry(
                pixelWidth: media.pixelWidth, pixelHeight: media.pixelHeight, framing: framing, canvasAspect: canvas.aspect
            )
            let settings = preset.settings(geometry: geometry, clipSeconds: 2)
            try addClip(of: media, start: settings.start, motion: settings.motion, to: &project)

            let url = try await export(project)
            let size = canvas.renderSize(shortSide: 720)
            for seconds in [0.05, 1.0, 1.9] {
                let frame = try await readFrame(of: url, atSeconds: seconds)
                XCTAssertEqual(frame.width, size.width, "\(canvas)")
                XCTAssertEqual(frame.height, size.height, "\(canvas)")
                for (x, y) in [(0.01, 0.01), (0.99, 0.01), (0.01, 0.99), (0.99, 0.99), (0.5, 0.01), (0.5, 0.99), (0.01, 0.5), (0.99, 0.5)] {
                    XCTAssertFalse(frame.isBlack(x: x, y: y), "\(canvas) \(preset): black at \(x), \(y) at \(seconds) s")
                }
            }
            // The picture really moved.
            let first = try await readFrame(of: url, atSeconds: 0.05)
            let last = try await readFrame(of: url, atSeconds: 1.9)
            XCTAssertNotEqual(first.data, last.data, "\(canvas) \(preset): nothing moved")
        }
    }

    /// Fit mode: the whole picture stays in view with bars beside it, and a
    /// zoom brings it up to cover them.
    func testFitModeKeepsItsBarsUntilTheZoomCoversThem() async throws {
        var project = try store.create(name: "Fit", canvas: .square1x1, frameRate: 30)
        let media = try await importPattern("pattern", into: &project)
        try addClip(of: media, start: FrameBox(zoom: 1), motion: zoomTo(2), mode: .fit, to: &project)
        let url = try await export(project)
        let early = try await readFrame(of: url, atSeconds: 0.05)
        XCTAssertTrue(early.isBlack(x: 0.5, y: 0.05), "a bar above the fitted picture at the start")
        XCTAssertTrue(early.isBlack(x: 0.5, y: 0.95), "a bar below the fitted picture at the start")
        XCTAssertFalse(early.isBlack(x: 0.02, y: 0.5), "the picture reaches the sides")
        let late = try await readFrame(of: url, atSeconds: 1.95)
        XCTAssertFalse(late.isBlack(x: 0.5, y: 0.05), "the zoom covers the top by the end")
        XCTAssertFalse(late.isBlack(x: 0.5, y: 0.95), "the zoom covers the bottom by the end")
    }

    /// The preview and every export size are assembled by the same code:
    /// the picture's placement, as a fraction of the frame, is the same at
    /// 720p (the preview's size), 1080p and 4K at every moment.
    func testThePreviewAndEveryExportSizePlaceThePictureAlike() async throws {
        var project = try store.create(name: "Sizes", canvas: .landscape16x9, frameRate: 30)
        let media = try await importPattern("pattern", into: &project)
        var motion = ClipMotion(endZoom: 2.2, endOffsetX: 0.3, endOffsetY: -0.2)
        motion.ease = EasingSpan(easing: .easeInOut)
        motion.keyframes = [MotionKeyframe(position: 0.4, box: FrameBox(zoom: 1.6, offsetX: -0.2, offsetY: 0.1))]
        let clipID = try addClip(of: media, start: FrameBox(zoom: 1), motion: motion, to: &project)
        let clip = try XCTUnwrap(project.timeline.clips.first { $0.id == clipID })

        var placements: [[CGAffineTransform]] = []
        let sides = [720, 1080, 2160]
        for side in sides {
            let size = project.canvas.renderSize(shortSide: side)
            let built = try await CompositionBuilder.build(
                project: project, mediaDirectory: store.mediaDirectory(for: project.id),
                renderSize: size, frameRate: 30
            )
            let instructions = built.videoComposition.instructions.compactMap { $0 as? FrameInstruction }
            XCTAssertFalse(instructions.isEmpty)
            var row: [CGAffineTransform] = []
            for step in 0..<60 {
                let time = CMTime(value: CMTimeValue(step), timescale: 30)
                let instruction = try XCTUnwrap(instructions.first { $0.timeRange.containsTime(time) })
                let placed = try XCTUnwrap(instruction.layers.first).placement(at: time)
                // As fractions of the frame, so sizes can be compared.
                row.append(CGAffineTransform(
                    a: placed.a * 640 / CGFloat(size.width), b: placed.b, c: placed.c,
                    d: placed.d * 360 / CGFloat(size.height),
                    tx: placed.tx / CGFloat(size.width), ty: placed.ty / CGFloat(size.height)
                ))
            }
            placements.append(row)
        }
        for step in 0..<60 {
            let preview = placements[0][step]
            // What the arithmetic shared with other platforms says.
            let box = clip.box(atTimelineOffset: MediaTime(seconds: Double(step) / 30))
            XCTAssertEqual(Double(preview.a), box.zoom, accuracy: 1e-4, "zoom at frame \(step)")
            XCTAssertEqual(Double(preview.tx), 0.5 + box.offsetX - box.zoom / 2, accuracy: 1e-4, "left edge at frame \(step)")
            XCTAssertEqual(Double(preview.ty), 0.5 + box.offsetY - box.zoom / 2, accuracy: 1e-4, "top edge at frame \(step)")
            for other in 1..<sides.count {
                let export = placements[other][step]
                XCTAssertEqual(export.a, preview.a, accuracy: 1e-5, "\(sides[other])p frame \(step)")
                XCTAssertEqual(export.d, preview.d, accuracy: 1e-5, "\(sides[other])p frame \(step)")
                XCTAssertEqual(export.tx, preview.tx, accuracy: 1e-5, "\(sides[other])p frame \(step)")
                XCTAssertEqual(export.ty, preview.ty, accuracy: 1e-5, "\(sides[other])p frame \(step)")
            }
        }
    }
}
