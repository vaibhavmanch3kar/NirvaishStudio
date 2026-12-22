import AVFoundation
import XCTest
@testable import NirvaishStudio

// The timeline's ruler, the catch on dragged edges, the sound bars and the
// transition on a join.

private func clipMedia(_ seconds: Double, name: String) -> MediaItem {
    MediaItem(
        id: UUID(), fileName: "\(name).mov", originalName: name, duration: MediaTime(seconds: seconds),
        pixelWidth: 640, pixelHeight: 360, hasAudio: false, kind: .video
    )
}

private func timeline(ofClipsLasting lengths: Double...) throws -> Timeline {
    var timeline = Timeline()
    for (index, seconds) in lengths.enumerated() {
        try TimelineEditor.append(
            TimelineEditor.makeClip(for: clipMedia(seconds, name: "clip\(index)")), to: &timeline
        )
    }
    return timeline
}

// MARK: Ruler

final class TimelineRulerTests: XCTestCase {
    func testLabelsStayApartAtEveryZoom() {
        XCTAssertEqual(TimelineRuler.labelStep(pixelsPerSecond: 400), 0.5)
        XCTAssertEqual(TimelineRuler.labelStep(pixelsPerSecond: 60), 2)
        XCTAssertEqual(TimelineRuler.labelStep(pixelsPerSecond: 8), 10)
        XCTAssertEqual(TimelineRuler.labelStep(pixelsPerSecond: 0), 600)
        // Over the whole range a pinch can reach, labels never crowd.
        for zoom in stride(from: 8.0, through: 400.0, by: 4.0) {
            let step = TimelineRuler.labelStep(pixelsPerSecond: zoom)
            XCTAssertGreaterThanOrEqual(step * zoom, 64, "labels too close at \(zoom) points a second")
        }
    }

    func testMarksCoverOnlyTheVideo() {
        // Asked for more than there is on both sides.
        let marks = TimelineRuler.marks(from: -3, to: 9, duration: 3, pixelsPerSecond: 60)
        XCTAssertEqual(marks.map(\.seconds), [0, 1, 2, 3])
        XCTAssertEqual(marks.map(\.label), ["0:00", nil, "0:02", nil])
    }

    func testMarksForAStretchInTheMiddle() {
        let marks = TimelineRuler.marks(from: 59.5, to: 64.2, duration: 600, pixelsPerSecond: 60)
        XCTAssertEqual(marks.map(\.seconds), [60, 61, 62, 63, 64])
        XCTAssertEqual(marks.compactMap(\.label), ["1:00", "1:02", "1:04"])
    }

    func testNothingIsDrawnPastTheEnd() {
        XCTAssertTrue(TimelineRuler.marks(from: 10, to: 20, duration: 3, pixelsPerSecond: 60).isEmpty)
        XCTAssertEqual(TimelineRuler.marks(from: 0, to: 5, duration: 0, pixelsPerSecond: 60).map(\.seconds), [0])
    }

    func testTimesAreWrittenAsMinutesAndSeconds() {
        XCTAssertEqual(TimelineRuler.label(0), "0:00")
        XCTAssertEqual(TimelineRuler.label(65), "1:05")
        XCTAssertEqual(TimelineRuler.label(0.5), "0:00.5")
        XCTAssertEqual(TimelineRuler.label(600), "10:00")
    }

    func testHalfSecondStepsAreLabelledWithTenths() {
        let marks = TimelineRuler.marks(from: 0, to: 1, duration: 10, pixelsPerSecond: 400)
        XCTAssertEqual(marks.count, 11)
        XCTAssertEqual(marks.compactMap(\.label), ["0:00", "0:00.5", "0:01"])
    }
}

// MARK: Catching on edges

final class TimelineSnapTests: XCTestCase {
    private let tenth = MediaTime(seconds: 0.1)

    func testAnEdgeNearAPointLandsExactlyOnIt() {
        let result = TimelineSnap.adjust(
            MediaTime(seconds: 0.95), edges: [MediaTime(seconds: 2)],
            points: [MediaTime(seconds: 3)], tolerance: tenth
        )
        XCTAssertEqual(result.delta, MediaTime(seconds: 1))
        XCTAssertEqual(result.point, MediaTime(seconds: 3))
    }

    func testAnEdgeFurtherAwayIsLeftAlone() {
        let result = TimelineSnap.adjust(
            MediaTime(seconds: 0.8), edges: [MediaTime(seconds: 2)],
            points: [MediaTime(seconds: 3)], tolerance: tenth
        )
        XCTAssertEqual(result.delta, MediaTime(seconds: 0.8))
        XCTAssertNil(result.point)
    }

    func testTheNearerOfTwoEdgesWins() {
        // An item from 1 to 2 seconds moved by 0.96: its start comes within
        // 0.04 of 2.0, its end within 0.06 of 2.9.
        let result = TimelineSnap.adjust(
            MediaTime(seconds: 0.96), edges: [MediaTime(seconds: 1), MediaTime(seconds: 2)],
            points: [MediaTime(seconds: 2), MediaTime(seconds: 2.9)], tolerance: tenth
        )
        XCTAssertEqual(result.point, MediaTime(seconds: 2))
        XCTAssertEqual(result.delta, MediaTime(seconds: 1))
    }

    func testMovingBackwardsCatchesToo() {
        let result = TimelineSnap.adjust(
            MediaTime(seconds: -1.03), edges: [MediaTime(seconds: 4)],
            points: [MediaTime(seconds: 3)], tolerance: tenth
        )
        XCTAssertEqual(result.delta, MediaTime(seconds: -1))
        XCTAssertEqual(result.point, MediaTime(seconds: 3))
    }

    func testPointsAreTheJoinsThePlayheadAndOtherItems() throws {
        var timeline = try timeline(ofClipsLasting: 3, 3)
        let dragged = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Dragged")), at: MediaTime(seconds: 0.5),
            size: Overlay.defaultTextSize, in: &timeline
        )
        let other = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Other")), at: MediaTime(seconds: 4),
            size: Overlay.defaultTextSize, in: &timeline
        )
        let otherItem = try XCTUnwrap(timeline.overlays.first { $0.id == other })
        let draggedItem = try XCTUnwrap(timeline.overlays.first { $0.id == dragged })

        let points = TimelineSnap.points(
            in: timeline, playhead: MediaTime(seconds: 1.25), excluding: dragged, includeClipEdges: true
        )
        XCTAssertEqual(points, points.sorted())
        for expected in [MediaTime.zero, MediaTime(seconds: 1.25), MediaTime(seconds: 3), MediaTime(seconds: 6),
                         otherItem.start, otherItem.end] {
            XCTAssertTrue(points.contains(expected), "\(expected.seconds) s should be a point")
        }
        // An item never catches on its own edges.
        XCTAssertFalse(points.contains(draggedItem.start))

        let withoutJoins = TimelineSnap.points(
            in: timeline, playhead: MediaTime(seconds: 1.25), excluding: nil, includeClipEdges: false
        )
        XCTAssertFalse(withoutJoins.contains(MediaTime(seconds: 3)))
        XCTAssertTrue(withoutJoins.contains(draggedItem.start))
        XCTAssertTrue(withoutJoins.contains(MediaTime(seconds: 1.25)))
    }

    func testATitleDraggedNearAJoinEndsExactlyOnIt() throws {
        var timeline = try timeline(ofClipsLasting: 3, 3)
        let id = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "Title")), at: MediaTime(seconds: 0.5),
            size: Overlay.defaultTextSize, in: &timeline
        )
        let item = try XCTUnwrap(timeline.overlays.first { $0.id == id })
        let points = TimelineSnap.points(in: timeline, playhead: .zero, excluding: id, includeClipEdges: true)
        // Dragged so its start is 0.06 s short of the join at 3 s.
        let wanted = MediaTime(seconds: 3 - 0.06) - item.start
        let result = TimelineSnap.adjust(wanted, edges: [item.start, item.end], points: points, tolerance: tenth)
        try TimelineEditor.moveOverlay(id: id, toStart: item.start + result.delta, in: &timeline)
        XCTAssertEqual(timeline.overlays.first { $0.id == id }?.start, MediaTime(seconds: 3))
        XCTAssertEqual(result.point, MediaTime(seconds: 3))
    }
}

// MARK: Sound bars

final class WaveformTests: XCTestCase {
    func testEachBarIsTheLoudestMomentItCovers() {
        let peaks: [Float] = [0, 0, 1, 1]
        XCTAssertEqual(Waveform.bars(from: peaks, sourceStart: 0, sourceDuration: 0.2, count: 2), [0, 1])
        XCTAssertEqual(Waveform.bars(from: peaks, sourceStart: 0, sourceDuration: 0.2, count: 4), [0, 0, 1, 1])
        XCTAssertEqual(Waveform.bars(from: [0.2, 0.9, 0.1, 0.3], sourceStart: 0, sourceDuration: 0.2, count: 2), [0.9, 0.3])
    }

    func testATrimmedClipShowsOnlyItsOwnPart() {
        let peaks: [Float] = [0, 0, 1, 1]
        XCTAssertEqual(Waveform.bars(from: peaks, sourceStart: 0.1, sourceDuration: 0.1, count: 2), [1, 1])
        XCTAssertEqual(Waveform.bars(from: peaks, sourceStart: 0, sourceDuration: 0.1, count: 2), [0, 0])
    }

    func testPastTheEndOfTheFileIsSilent() {
        let bars = Waveform.bars(from: [1, 1], sourceStart: 0, sourceDuration: 0.2, count: 4)
        XCTAssertEqual(bars, [1, 1, 0, 0])
        XCTAssertEqual(Waveform.bars(from: [], sourceStart: 0, sourceDuration: 1, count: 3), [0, 0, 0])
        XCTAssertEqual(Waveform.bars(from: [1], sourceStart: 0, sourceDuration: 1, count: 0), [])
    }

    func testMoreBarsThanMeasurementsRepeatsThem() {
        let bars = Waveform.bars(from: [0.5, 1], sourceStart: 0, sourceDuration: 0.1, count: 4)
        XCTAssertEqual(bars, [0.5, 0.5, 1, 1])
    }

    func testTheLoudestMomentFillsTheHeight() {
        let scaled = Waveform.normalized([0.1, 0.2])
        XCTAssertEqual(scaled[0], 0.5, accuracy: 0.001)
        XCTAssertEqual(scaled[1], 1, accuracy: 0.001)
        XCTAssertEqual(Waveform.normalized([0, 0]), [0, 0])
        // A file that is all but silent is not blown up to full height.
        XCTAssertEqual(Waveform.normalized([0.01])[0], 0.2, accuracy: 0.001)
    }
}

final class WaveformFileTests: XCTestCase {
    private var root: URL!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("waveform-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// A sound file that is silent for `quiet` seconds and then a steady
    /// tone for `loud` seconds.
    private func makeQuietThenLoud(quiet: Double, loud: Double) throws -> URL {
        let rate = 44_100
        let count = Int((quiet + loud) * Double(rate))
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
            let level = time < quiet ? 0.0 : 0.5
            let sample = Int16(level * sin(2 * Double.pi * 440 * time) * Double(Int16.max))
            append16(UInt16(bitPattern: sample))
        }
        let url = root.appendingPathComponent("quiet-then-loud-\(UUID().uuidString).wav")
        try data.write(to: url)
        return url
    }

    func testTheBarsFollowTheSoundInTheFile() async throws {
        let url = try makeQuietThenLoud(quiet: 1, loud: 1)
        let peaks = await WaveformProvider.shared.peaks(for: url, duration: MediaTime(seconds: 2))
        // One measurement for every twentieth of a second.
        XCTAssertGreaterThanOrEqual(peaks.count, 38)
        XCTAssertLessThanOrEqual(peaks.count, 42)
        XCTAssertEqual(peaks.max() ?? 0, 1, accuracy: 0.001, "the loudest moment should fill the height")

        let bars = Waveform.bars(from: peaks, sourceStart: 0, sourceDuration: 2, count: 4)
        XCTAssertLessThan(bars[0], 0.05, "the silent first second should be flat")
        XCTAssertGreaterThan(bars[2], 0.8, "the tone should be tall")
        XCTAssertGreaterThan(bars[3], 0.8)

        // A clip trimmed to the second half shows only the tone.
        let trimmed = Waveform.bars(from: peaks, sourceStart: 1.1, sourceDuration: 0.8, count: 8)
        XCTAssertTrue(trimmed.allSatisfy { $0 > 0.8 }, "\(trimmed)")

        // Asked again, the same answer comes back without measuring again.
        let again = await WaveformProvider.shared.peaks(for: url, duration: MediaTime(seconds: 2))
        XCTAssertEqual(again, peaks)
    }

    func testAVideoWithoutSoundHasNoBars() async throws {
        let url = root.appendingPathComponent("silent.mov")
        try await FixtureVideo.make(at: url, width: 320, height: 180, seconds: 1, red: 10, green: 200, blue: 10)
        let peaks = await WaveformProvider.shared.peaks(for: url, duration: MediaTime(seconds: 1))
        XCTAssertTrue(peaks.allSatisfy { $0 == 0 }, "\(peaks)")
    }

    func testAMissingFileGivesNoBarsRatherThanAnError() async {
        let peaks = await WaveformProvider.shared.peaks(
            for: root.appendingPathComponent("not-there.wav"), duration: MediaTime(seconds: 1)
        )
        XCTAssertTrue(peaks.isEmpty)
    }
}

// MARK: One transition on every join

final class TransitionOnEveryJoinTests: XCTestCase {
    func testEveryJoinGetsTheTransitionAndTheFirstClipNone() throws {
        var timeline = try timeline(ofClipsLasting: 3, 3, 3)
        let transition = ClipTransition(kind: .wipe, duration: MediaTime(seconds: 0.4))
        let joins = try TimelineEditor.setTransitionOnEveryJoin(transition, in: &timeline)
        XCTAssertEqual(joins, 2)
        XCTAssertNil(timeline.clips[0].transitionIn)
        XCTAssertEqual(timeline.clips[1].transitionIn?.kind, .wipe)
        XCTAssertEqual(timeline.clips[2].transitionIn?.kind, .wipe)
        XCTAssertEqual(timeline.clips[2].transitionIn?.duration, MediaTime(seconds: 0.4))
        // Two overlaps of 0.4 s come off nine seconds.
        XCTAssertEqual(timeline.duration.seconds, 8.2, accuracy: 0.001)
    }

    func testTakingThemAllAwayGivesTheLengthBack() throws {
        var timeline = try timeline(ofClipsLasting: 3, 3, 3)
        try TimelineEditor.setTransition(
            clipID: timeline.clips[1].id,
            transition: ClipTransition(kind: .zoom, duration: MediaTime(seconds: 1)), in: &timeline
        )
        try TimelineEditor.setTransitionOnEveryJoin(nil, in: &timeline)
        XCTAssertTrue(timeline.clips.allSatisfy { $0.transitionIn == nil })
        XCTAssertEqual(timeline.duration, MediaTime(seconds: 9))
    }

    func testOneClipHasNoJoin() throws {
        var timeline = try timeline(ofClipsLasting: 3)
        let joins = try TimelineEditor.setTransitionOnEveryJoin(
            ClipTransition(kind: .crossfade, duration: MediaTime(seconds: 0.5)), in: &timeline
        )
        XCTAssertEqual(joins, 0)
        XCTAssertNil(timeline.clips[0].transitionIn)
    }
}
