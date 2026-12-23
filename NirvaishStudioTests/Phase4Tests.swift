import AVFoundation
import CoreImage
import UIKit
import XCTest
@testable import NirvaishStudio

// MARK: Keyframes: the rules

final class KeyframeRuleTests: XCTestCase {
    private let media = MediaItem(
        id: UUID(), fileName: "a.mov", originalName: "A",
        duration: MediaTime(seconds: 10), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
    )

    /// A ten-second video with one title from 1 s to 4 s.
    private func makeTimeline() throws -> (Timeline, UUID) {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &timeline)
        let id = try TimelineEditor.addOverlay(
            .text(TextStyle(text: "नमस्कार")), at: MediaTime(seconds: 1), size: 0.07, in: &timeline
        )
        return (timeline, id)
    }

    private func state(x: Double, size: Double = 0.07) -> OverlayState {
        OverlayState(centerX: x, centerY: 0.5, size: size, rotationDegrees: 0, opacity: 1)
    }

    func testOverlayWithoutKeyframesKeepsItsOwnValues() throws {
        let (timeline, _) = try makeTimeline()
        let overlay = timeline.overlays[0]
        XCTAssertFalse(overlay.isAnimated)
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 1)), overlay.baseState)
        XCTAssertEqual(overlay.largestSize, 0.07)
    }

    func testOverlayGlidesBetweenKeyframesAndHoldsOutsideThem() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 0.5), state: state(x: 0.2), in: &timeline)
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 2.5), state: state(x: 0.8), in: &timeline)
        let overlay = timeline.overlays[0]
        XCTAssertTrue(overlay.isAnimated)
        XCTAssertEqual(overlay.state(at: .zero).centerX, 0.2, accuracy: 0.0001)
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 0.5)).centerX, 0.2, accuracy: 0.0001)
        // Half-way in time is half-way in place; a quarter of the way in time
        // is less than a quarter of the way, because the motion eases in.
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 1.5)).centerX, 0.5, accuracy: 0.0001)
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 1)).centerX, 0.2 + 0.6 * 0.15625, accuracy: 0.0001)
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 2.5)).centerX, 0.8, accuracy: 0.0001)
        XCTAssertEqual(overlay.state(at: MediaTime(seconds: 3)).centerX, 0.8, accuracy: 0.0001)
        XCTAssertEqual(overlay.resolved(at: MediaTime(seconds: 1.5)).centerX, 0.5, accuracy: 0.0001)
    }

    func testKeyframesStayInOrderAndReplaceAtTheSameMoment() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 2), state: state(x: 0.8), in: &timeline)
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 0), state: state(x: 0.2), in: &timeline)
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 2), state: state(x: 0.6), in: &timeline)
        let keyframes = timeline.overlays[0].keyframes
        XCTAssertEqual(keyframes.map(\.time.seconds), [0, 2])
        XCTAssertEqual(keyframes[1].state.centerX, 0.6)
    }

    func testKeyframeValuesAndTimesAreKeptInRange() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(
            overlayID: id, at: MediaTime(seconds: 99),
            state: OverlayState(centerX: 4, centerY: -1, size: 9, rotationDegrees: 900, opacity: 7),
            in: &timeline
        )
        let keyframe = try XCTUnwrap(timeline.overlays[0].keyframes.first)
        XCTAssertEqual(keyframe.time, timeline.overlays[0].duration)
        XCTAssertEqual(keyframe.state.centerX, 1)
        XCTAssertEqual(keyframe.state.centerY, 0)
        XCTAssertEqual(keyframe.state.size, Overlay.textSizeRange.upperBound)
        XCTAssertEqual(keyframe.state.rotationDegrees, 180)
        XCTAssertEqual(keyframe.state.opacity, 1)
        XCTAssertEqual(timeline.overlays[0].largestSize, Overlay.textSizeRange.upperBound)
    }

    func testRemovingTheLastKeyframeLeavesTheOverlayWhereItWas() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 1), state: state(x: 0.3), in: &timeline)
        XCTAssertThrowsError(try TimelineEditor.removeKeyframe(overlayID: id, at: MediaTime(seconds: 2), in: &timeline))
        try TimelineEditor.removeKeyframe(overlayID: id, at: MediaTime(seconds: 1), in: &timeline)
        XCTAssertFalse(timeline.overlays[0].isAnimated)
        XCTAssertEqual(timeline.overlays[0].centerX, 0.3)
    }

    func testClearingAnimationKeepsTheLookAtThatMoment() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(overlayID: id, at: .zero, state: state(x: 0.2), in: &timeline)
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 2), state: state(x: 0.8), in: &timeline)
        try TimelineEditor.clearKeyframes(overlayID: id, keepingStateAt: MediaTime(seconds: 1), in: &timeline)
        XCTAssertTrue(timeline.overlays[0].keyframes.isEmpty)
        XCTAssertEqual(timeline.overlays[0].centerX, 0.5, accuracy: 0.0001)
    }

    func testTrimmingTheStartKeepsKeyframesAtTheSameMomentOfTheVideo() throws {
        var (timeline, id) = try makeTimeline()
        // Two seconds into the overlay is three seconds into the video.
        try TimelineEditor.setKeyframe(overlayID: id, at: MediaTime(seconds: 2), state: state(x: 0.8), in: &timeline)
        try TimelineEditor.trimOverlay(id: id, edge: .leading, by: MediaTime(seconds: 1), in: &timeline)
        let overlay = timeline.overlays[0]
        XCTAssertEqual(overlay.start.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(overlay.keyframes[0].time.seconds, 1, accuracy: 0.001)
    }

    func testFilesSavedBeforeFormatFourGetDefaults() throws {
        var (timeline, id) = try makeTimeline()
        try TimelineEditor.setKeyframe(overlayID: id, at: .zero, state: state(x: 0.2), in: &timeline)
        var overlay = timeline.overlays[0]
        overlay.isBehindVideo = true
        overlay.chromaKey = ChromaKey()
        let data = try JSONEncoder().encode(overlay)
        XCTAssertEqual(try JSONDecoder().decode(Overlay.self, from: data), overlay)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["keyframes", "isBehindVideo", "chromaKey"] {
            json.removeValue(forKey: key)
        }
        let old = try JSONDecoder().decode(Overlay.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(old.keyframes.isEmpty)
        XCTAssertFalse(old.isBehindVideo)
        XCTAssertNil(old.chromaKey)
        XCTAssertEqual(old.start, overlay.start)

        var audio = AudioClip(mediaID: UUID(), start: .zero, sourceStart: .zero, duration: MediaTime(seconds: 2))
        audio.role = .voice
        let audioData = try JSONEncoder().encode(audio)
        XCTAssertEqual(try JSONDecoder().decode(AudioClip.self, from: audioData), audio)
        var audioJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: audioData) as? [String: Any])
        audioJSON.removeValue(forKey: "role")
        audioJSON.removeValue(forKey: "ducksUnderVoice")
        let oldAudio = try JSONDecoder().decode(AudioClip.self, from: JSONSerialization.data(withJSONObject: audioJSON))
        XCTAssertEqual(oldAudio.role, .music)
        XCTAssertFalse(oldAudio.ducksUnderVoice)

        var clip = TimelineEditor.makeClip(for: media)
        clip.motion = ClipMotion(endZoom: 2, endOffsetX: 0.1, endOffsetY: 0)
        clip.chromaKey = ChromaKey(hue: ChromaKey.blueHue, tolerance: 0.2)
        XCTAssertEqual(try JSONDecoder().decode(Clip.self, from: JSONEncoder().encode(clip)), clip)
    }
}

// MARK: Sound: the rules

final class SoundRuleTests: XCTestCase {
    private let media = MediaItem(
        id: UUID(), fileName: "a.mov", originalName: "A",
        duration: MediaTime(seconds: 10), pixelWidth: 1920, pixelHeight: 1080, hasAudio: true
    )

    private func makeTimeline() throws -> Timeline {
        var timeline = Timeline()
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &timeline)
        return timeline
    }

    private func music(ducks: Bool) -> AudioClip {
        var clip = AudioClip(mediaID: UUID(), start: .zero, sourceStart: .zero, duration: MediaTime(seconds: 10))
        clip.ducksUnderVoice = ducks
        return clip
    }

    private let voice = [(start: MediaTime(seconds: 4), end: MediaTime(seconds: 6))]

    func testMusicDipsUnderAVoiceAndComesBack() {
        let clip = music(ducks: true)
        func gain(_ seconds: Double) -> Double {
            AudioEnvelope.gain(of: clip, at: MediaTime(seconds: seconds), voiceRanges: voice)
        }
        XCTAssertEqual(gain(2), 1, accuracy: 0.001)
        XCTAssertEqual(gain(3.85), 0.625, accuracy: 0.001)
        XCTAssertEqual(gain(4), 0.25, accuracy: 0.001)
        XCTAssertEqual(gain(5), 0.25, accuracy: 0.001)
        XCTAssertEqual(gain(6.15), 0.625, accuracy: 0.001)
        XCTAssertEqual(gain(7), 1, accuracy: 0.001)
    }

    func testMusicNotSetToDipIsLeftAlone() {
        let clip = music(ducks: false)
        XCTAssertEqual(AudioEnvelope.gain(of: clip, at: MediaTime(seconds: 5), voiceRanges: voice), 1, accuracy: 0.001)
        XCTAssertEqual(AudioEnvelope.points(for: clip, voiceRanges: voice).map(\.time.seconds), [0, 10])
    }

    func testFadesAndTheDipCombine() {
        var clip = music(ducks: true)
        clip.volume = 0.8
        clip.fadeIn = MediaTime(seconds: 2)
        clip.fadeOut = MediaTime(seconds: 2)
        XCTAssertEqual(AudioEnvelope.gain(of: clip, at: MediaTime(seconds: 1), voiceRanges: voice), 0.4, accuracy: 0.001)
        XCTAssertEqual(AudioEnvelope.gain(of: clip, at: MediaTime(seconds: 5), voiceRanges: voice), 0.2, accuracy: 0.001)
        XCTAssertEqual(AudioEnvelope.gain(of: clip, at: MediaTime(seconds: 9), voiceRanges: voice), 0.4, accuracy: 0.001)

        let points = AudioEnvelope.points(for: clip, voiceRanges: voice)
        XCTAssertEqual(points.map(\.time.seconds), [0, 2, 3.7, 4, 6, 6.3, 8, 10])
        XCTAssertEqual(points.first?.gain ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(points.last?.gain ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(points[3].gain, 0.2, accuracy: 0.001)
    }

    func testOnlyAudibleVoiceClipsMakeMusicDip() throws {
        var timeline = try makeTimeline()
        var spoken = AudioClip(mediaID: UUID(), start: MediaTime(seconds: 4), sourceStart: .zero, duration: MediaTime(seconds: 2))
        spoken.role = .voice
        var muted = spoken
        muted.id = UUID()
        muted.start = MediaTime(seconds: 8)
        muted.isMuted = true
        timeline.audioClips = [music(ducks: true), spoken, muted]
        let ranges = AudioEnvelope.voiceRanges(in: timeline)
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges.first?.start.seconds, 4)
        XCTAssertEqual(ranges.first?.end.seconds, 6)
    }

    func testVoiceClipsNeverDip() throws {
        var timeline = try makeTimeline()
        let id = try TimelineEditor.addAudio(media: media, at: .zero, in: &timeline)
        try TimelineEditor.setAudioDucking(id: id, ducks: true, in: &timeline)
        XCTAssertTrue(timeline.audioClips[0].ducksUnderVoice)
        try TimelineEditor.setAudioRole(id: id, role: .voice, in: &timeline)
        XCTAssertEqual(timeline.audioClips[0].role, .voice)
        XCTAssertFalse(timeline.audioClips[0].ducksUnderVoice)
        try TimelineEditor.setAudioDucking(id: id, ducks: true, in: &timeline)
        XCTAssertFalse(timeline.audioClips[0].ducksUnderVoice)
    }

    func testSoundCanBeSeparatedFromAClip() throws {
        var timeline = try makeTimeline()
        _ = try TimelineEditor.split(at: MediaTime(seconds: 4), in: &timeline)
        let second = timeline.clips[1]
        try TimelineEditor.setVolume(clipID: second.id, volume: 0.5, in: &timeline)

        let audioID = try TimelineEditor.detachAudio(clipID: second.id, mediaHasAudio: true, in: &timeline)
        let audio = try XCTUnwrap(timeline.audioClips.first { $0.id == audioID })
        XCTAssertEqual(audio.mediaID, media.id)
        XCTAssertEqual(audio.start.seconds, 4, accuracy: 0.001)
        XCTAssertEqual(audio.sourceStart.seconds, 4, accuracy: 0.001)
        XCTAssertEqual(audio.duration.seconds, 6, accuracy: 0.001)
        XCTAssertEqual(audio.volume, 0.5)
        XCTAssertTrue(timeline.clips[1].isMuted)

        // Already silent, so there is nothing left to separate.
        XCTAssertThrowsError(try TimelineEditor.detachAudio(clipID: second.id, mediaHasAudio: true, in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .noSound)
        }
        XCTAssertThrowsError(try TimelineEditor.detachAudio(clipID: timeline.clips[0].id, mediaHasAudio: false, in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .noSound)
        }
        try TimelineEditor.setSpeed(clipID: timeline.clips[0].id, speed: 2, in: &timeline)
        XCTAssertThrowsError(try TimelineEditor.detachAudio(clipID: timeline.clips[0].id, mediaHasAudio: true, in: &timeline)) {
            XCTAssertEqual($0 as? TimelineEditError, .speedChanged)
        }
    }

    func testCuttingStretchesOutClosesTheGaps() throws {
        var timeline = try makeTimeline()
        let original = timeline.clips[0]
        let removed = try TimelineEditor.cutOut(
            clipID: original.id, ranges: [(start: 5, end: 7), (start: 2, end: 3)], in: &timeline
        )
        XCTAssertEqual(removed, 2)
        XCTAssertEqual(timeline.clips.count, 3)
        XCTAssertEqual(timeline.clips[0].id, original.id)
        XCTAssertEqual(timeline.clips.map(\.sourceStart.seconds), [0, 3, 7])
        XCTAssertEqual(timeline.clips.map(\.duration.seconds), [2, 2, 3])
        XCTAssertEqual(timeline.duration.seconds, 7, accuracy: 0.001)
        XCTAssertEqual(Set(timeline.clips.map(\.id)).count, 3)
    }

    func testCuttingFollowsTheSpeedAndTheEdges() throws {
        var timeline = try makeTimeline()
        let id = timeline.clips[0].id
        try TimelineEditor.setSpeed(clipID: id, speed: 2, in: &timeline)
        // Five seconds on the timeline. Cutting 0 to 1 and 4 to 5 leaves the
        // middle, which begins two seconds into the source.
        try TimelineEditor.cutOut(clipID: id, ranges: [(start: 0, end: 1), (start: 4, end: 9)], in: &timeline)
        XCTAssertEqual(timeline.clips.count, 1)
        XCTAssertEqual(timeline.clips[0].sourceStart.seconds, 2, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].duration.seconds, 3, accuracy: 0.001)
        XCTAssertEqual(timeline.clips[0].speed, 2)

        XCTAssertThrowsError(try TimelineEditor.cutOut(
            clipID: timeline.clips[0].id, ranges: [(start: 0, end: 3)], in: &timeline
        )) {
            XCTAssertEqual($0 as? TimelineEditError, .nothingLeft)
        }
        XCTAssertEqual(try TimelineEditor.cutOut(clipID: timeline.clips[0].id, ranges: [], in: &timeline), 0)
        XCTAssertEqual(timeline.clips.count, 1)
    }

    func testSilencesAreFoundWithRoomLeftAroundTheSpeech() {
        // A tenth of a second per window: one second loud, two quiet, one loud.
        let envelope: [Float] = Array(repeating: 0.3, count: 10)
            + Array(repeating: 0.001, count: 20)
            + Array(repeating: 0.3, count: 10)
        let found = SilenceDetector.silences(envelope: envelope, windowSeconds: 0.1)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.start ?? 0, 1.15, accuracy: 0.001)
        XCTAssertEqual(found.first?.end ?? 0, 2.85, accuracy: 0.001)
    }

    func testShortPausesAreLeftAndEdgesNeedNoRoom() {
        let short: [Float] = Array(repeating: 0.3, count: 10)
            + Array(repeating: 0, count: 5)
            + Array(repeating: 0.3, count: 10)
        XCTAssertTrue(SilenceDetector.silences(envelope: short, windowSeconds: 0.1).isEmpty)

        let quietEnds: [Float] = Array(repeating: 0, count: 10)
            + Array(repeating: 0.3, count: 10)
            + Array(repeating: 0, count: 10)
        let found = SilenceDetector.silences(envelope: quietEnds, windowSeconds: 0.1)
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(found[0].start, 0, accuracy: 0.001)
        XCTAssertEqual(found[0].end, 0.85, accuracy: 0.001)
        XCTAssertEqual(found[1].start, 2.15, accuracy: 0.001)
        XCTAssertEqual(found[1].end, 3, accuracy: 0.001)
        XCTAssertTrue(SilenceDetector.silences(envelope: [], windowSeconds: 0.1).isEmpty)
    }

    func testWordsAreGroupedIntoReadableCaptions() {
        let words = [
            CaptionWord(text: "आज", start: 0.0, duration: 0.3),
            CaptionWord(text: "आपण", start: 0.4, duration: 0.3),
            CaptionWord(text: "पुरणपोळी", start: 0.8, duration: 0.6),
            CaptionWord(text: "बनवणार", start: 1.5, duration: 0.5),
            CaptionWord(text: "आहोत", start: 2.1, duration: 0.4),
            CaptionWord(text: " ", start: 2.6, duration: 0.1),
            // A long pause starts a new caption.
            CaptionWord(text: "चला", start: 4.0, duration: 0.3),
            CaptionWord(text: "सुरू", start: 4.4, duration: 0.3),
            CaptionWord(text: "करूया", start: 4.8, duration: 0.4),
        ]
        let lines = CaptionBuilder.lines(from: words, maxCharacters: 15)
        XCTAssertEqual(lines.map(\.text), ["आज आपण पुरणपोळी", "बनवणार आहोत", "चला सुरू करूया"])
        XCTAssertEqual(lines[0].start, 0, accuracy: 0.001)
        XCTAssertEqual(lines[0].end, 1.4, accuracy: 0.001)
        XCTAssertEqual(lines[2].start, 4, accuracy: 0.001)
        XCTAssertEqual(lines[2].end, 5.2, accuracy: 0.001)
        XCTAssertTrue(CaptionBuilder.lines(from: []).isEmpty)
    }

    func testCaptionsBecomeTitlesInsideTheVideo() throws {
        var timeline = try makeTimeline()
        var style = TextStyle(text: "")
        style.hasBackground = true
        let added = try TimelineEditor.addCaptions([
            CaptionLine(text: "पहिली ओळ", start: 1, end: 3),
            CaptionLine(text: "दुसरी ओळ", start: 3, end: 5),
            // Runs past the end of the video, and one that starts after it.
            CaptionLine(text: "शेवट", start: 9, end: 14),
            CaptionLine(text: "नंतर", start: 12, end: 13),
        ], style: style, in: &timeline)
        XCTAssertEqual(added.count, 3)
        let overlays = timeline.overlays
        XCTAssertEqual(overlays.count, 3)
        if case .text(let first) = overlays[0].content {
            XCTAssertEqual(first.text, "पहिली ओळ")
            XCTAssertTrue(first.hasBackground)
        } else {
            XCTFail("a caption should be a title")
        }
        XCTAssertEqual(overlays[2].end.seconds, 10, accuracy: 0.001)
        XCTAssertGreaterThan(overlays[0].centerY, 0.7)
        // Back to back, so they share a row.
        XCTAssertEqual(Set(overlays.map(\.lane)), [0])
    }
}

// MARK: Green screen and animation, drawn

final class GreenScreenAndAnimationDrawingTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 400, height: 200)

    private func pixel(_ image: CIImage, _ x: CGFloat, _ y: CGFloat) -> (red: Int, green: Int, blue: Int) {
        var bytes = [UInt8](repeating: 0, count: 4)
        OverlayRenderer.ciContext.render(
            image, toBitmap: &bytes, rowBytes: 4,
            bounds: CGRect(x: x, y: y, width: 1, height: 1),
            format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }

    private func flat(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> CIImage {
        CIImage(color: CIColor(red: red, green: green, blue: blue)).cropped(to: frame)
    }

    func testWhichColoursAGreenScreenRemoves() {
        let green = ChromaKey()
        XCTAssertTrue(green.removes(red: 0, green: 1, blue: 0))
        XCTAssertTrue(green.removes(red: 0.2, green: 0.8, blue: 0.25))
        XCTAssertFalse(green.removes(red: 0, green: 0, blue: 1))
        XCTAssertFalse(green.removes(red: 1, green: 0, blue: 0))
        // Greys, dark shadows and skin tones stay.
        XCTAssertFalse(green.removes(red: 0.5, green: 0.5, blue: 0.5))
        XCTAssertFalse(green.removes(red: 0, green: 0.15, blue: 0))
        XCTAssertFalse(green.removes(red: 0.9, green: 0.7, blue: 0.6))
        XCTAssertFalse(green.removes(red: 1, green: 1, blue: 1))

        let blue = ChromaKey(hue: ChromaKey.blueHue, tolerance: 0.1)
        XCTAssertTrue(blue.removes(red: 0, green: 0, blue: 1))
        XCTAssertFalse(blue.removes(red: 0, green: 1, blue: 0))
        XCTAssertEqual(ChromaKey(hue: 5, tolerance: 9).clamped(), ChromaKey(hue: 1, tolerance: 0.25))
    }

    func testGreenBecomesSeeThroughAndOtherColoursStay() {
        let red = flat(1, 0, 0)
        let keyedGreen = ChromaKeyRenderer.apply(ChromaKey(), to: flat(0, 1, 0)).composited(over: red)
        let through = pixel(keyedGreen, 200, 100)
        XCTAssertGreaterThan(through.red, 230, "the red behind should show, got \(through)")
        XCTAssertLessThan(through.green, 30, "the green should be gone, got \(through)")

        let keyedBlue = ChromaKeyRenderer.apply(ChromaKey(), to: flat(0, 0, 1)).composited(over: red)
        let kept = pixel(keyedBlue, 200, 100)
        XCTAssertGreaterThan(kept.blue, 230, "blue is not the removed colour, got \(kept)")
        XCTAssertLessThan(kept.red, 30, "blue should still cover the red, got \(kept)")

        let keyedWhite = ChromaKeyRenderer.apply(ChromaKey(), to: flat(1, 1, 1)).composited(over: red)
        let white = pixel(keyedWhite, 200, 100)
        XCTAssertGreaterThan(white.green, 230, "white stays, got \(white)")
        XCTAssertEqual(ChromaKeyRenderer.cube(for: ChromaKey()).count, 32 * 32 * 32 * 4 * MemoryLayout<Float>.size)
    }

    /// A white square, 100 pixels a side, centred on the origin as overlay
    /// pictures are.
    private let square = CIImage(color: .white).cropped(to: CGRect(x: -50, y: -50, width: 100, height: 100))

    private func animatedOverlay(from first: OverlayState, to second: OverlayState) -> Overlay {
        var overlay = Overlay(
            content: .text(TextStyle(text: "x")), start: MediaTime(seconds: 1), duration: MediaTime(seconds: 2), size: first.size
        )
        overlay.keyframes = [
            OverlayKeyframe(time: .zero, state: first),
            OverlayKeyframe(time: MediaTime(seconds: 2), state: second),
        ]
        return overlay
    }

    private func drawn(_ overlay: Overlay, atSeconds seconds: Double) -> CIImage {
        let rendered = RenderedOverlay(
            overlay: overlay, base: square, renderSize: frame.size,
            start: overlay.start.cmTime, end: overlay.end.cmTime
        )
        return rendered.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
            .composited(over: flat(0, 0, 0)).cropped(to: frame)
    }

    func testAnimatedOverlayMovesAcrossTheFrame() {
        let overlay = animatedOverlay(
            from: OverlayState(centerX: 0.25, centerY: 0.5, size: 0.1, rotationDegrees: 0, opacity: 1),
            to: OverlayState(centerX: 0.75, centerY: 0.5, size: 0.1, rotationDegrees: 0, opacity: 1)
        )
        // The overlay starts one second into the video.
        let start = drawn(overlay, atSeconds: 1)
        XCTAssertGreaterThan(pixel(start, 100, 100).red, 230)
        XCTAssertLessThan(pixel(start, 300, 100).red, 30)
        let middle = drawn(overlay, atSeconds: 2)
        XCTAssertGreaterThan(pixel(middle, 200, 100).red, 230)
        XCTAssertLessThan(pixel(middle, 100, 100).red, 30)
        let end = drawn(overlay, atSeconds: 3)
        XCTAssertGreaterThan(pixel(end, 300, 100).red, 230)
        XCTAssertLessThan(pixel(end, 100, 100).red, 30)
    }

    func testAnimatedOverlayGrowsAndFades() {
        let overlay = animatedOverlay(
            from: OverlayState(centerX: 0.5, centerY: 0.5, size: 0.1, rotationDegrees: 0, opacity: 1),
            to: OverlayState(centerX: 0.5, centerY: 0.5, size: 0.2, rotationDegrees: 0, opacity: 0.5)
        )
        XCTAssertEqual(OverlayRenderer.referenceSize(of: overlay), 0.2)
        // Drawn at its largest size: half as big at the start, full at the end.
        let start = drawn(overlay, atSeconds: 1)
        XCTAssertGreaterThan(pixel(start, 215, 100).red, 230)
        XCTAssertLessThan(pixel(start, 240, 100).red, 30)
        let end = drawn(overlay, atSeconds: 3)
        let faded = pixel(end, 240, 100)
        XCTAssertGreaterThan(faded.red, 90, "full size but half see-through, got \(faded)")
        XCTAssertLessThan(faded.red, 220, "full size but half see-through, got \(faded)")
    }

    func testOverlayWithoutAnimationIsPlacedOnce() {
        var overlay = Overlay(
            content: .text(TextStyle(text: "x")), start: .zero, duration: MediaTime(seconds: 2), size: 0.1
        )
        overlay.centerX = 0.25
        let rendered = RenderedOverlay(
            overlay: overlay, base: square, renderSize: frame.size,
            start: .zero, end: overlay.end.cmTime
        )
        XCTAssertNotNil(rendered.fixed)
        XCTAssertEqual(rendered.image(at: .zero).extent, CGRect(x: 50, y: 50, width: 100, height: 100))
    }

    func testSlowMovePlacesTheClipPartWayThrough() {
        var layer = FrameLayer(trackID: 1, transform: .identity, look: ClipLook())
        XCTAssertEqual(layer.placement(at: CMTime(seconds: 5, preferredTimescale: 600)), .identity)
        layer.setMove(
            MotionPath(start: FrameBox(), motion: ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0)),
            placements: [.identity, CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: -100, ty: -50)]
        )
        layer.start = CMTime(seconds: 1, preferredTimescale: 600)
        layer.duration = CMTime(seconds: 2, preferredTimescale: 600)
        let middle = layer.placement(at: CMTime(seconds: 2, preferredTimescale: 600))
        XCTAssertEqual(middle.a, 1.5, accuracy: 0.001)
        XCTAssertEqual(middle.tx, -50, accuracy: 0.001)
        XCTAssertEqual(layer.placement(at: .zero).a, 1, accuracy: 0.001)
        XCTAssertEqual(layer.placement(at: CMTime(seconds: 9, preferredTimescale: 600)).a, 2, accuracy: 0.001)
    }
}

// MARK: Exported files

/// Exports real files with green screen, animation, a slow move and ducked
/// music, then reads pixels and sound back. Runs only on a Mac or macOS
/// build machine.
@MainActor
final class Phase4ExportTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("phase4-export-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        store = ProjectStore(rootURL: root.appendingPathComponent("Projects", isDirectory: true))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        ExportService.clearExports()
    }

    // MARK: Helpers

    private typealias RGB = (red: Int, green: Int, blue: Int)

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

    private func isWhite(_ color: RGB) -> Bool {
        color.red > 190 && color.green > 190 && color.blue > 190
    }

    private func isBlue(_ color: RGB) -> Bool {
        color.blue > color.red + 80 && color.blue > color.green + 80
    }

    private func isBlack(_ color: RGB) -> Bool {
        color.red + color.green + color.blue < 120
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

    private func importWhitePicture(width: Int, height: Int, into project: inout Project) async throws -> MediaItem {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let url = root.appendingPathComponent("white-\(UUID().uuidString).png")
        try XCTUnwrap(image.pngData()).write(to: url)
        let media = try await MediaImporter.importImage(
            at: url, originalName: "white.png", into: store.mediaDirectory(for: project.id)
        )
        project.media.append(media)
        return media
    }

    /// A 16-bit mono WAV file. `loudness` gives the level (0 to 1) of the
    /// tone at each second-fraction of the file.
    private func makeTone(named name: String, seconds: Double, loudness: (Double) -> Double) throws -> URL {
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
            let value = sin(2 * Double.pi * 440 * time) * loudness(time)
            append16(UInt16(bitPattern: Int16(value * 32_767)))
        }
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url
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

    // MARK: Tests

    func testPictureBehindTheVideoShowsThroughAGreenScreen() async throws {
        var project = try store.create(name: "Green", canvas: .landscape16x9, frameRate: 30)
        _ = try await importClip("green", red: 0, green: 255, blue: 0, into: &project)
        _ = try await importClip("green again", red: 0, green: 255, blue: 0, into: &project)
        let picture = try await importWhitePicture(width: 320, height: 180, into: &project)

        // The first clip has its green removed; the second is left as it is.
        var keyed = project.timeline.clips[0]
        keyed.chromaKey = ChromaKey()
        try TimelineEditor.updateClip(keyed, in: &project.timeline)

        // A white picture covering the canvas, behind the video, for all of it.
        let id = try TimelineEditor.addOverlay(
            .image(mediaID: picture.id), at: .zero, size: 1, in: &project.timeline
        )
        try TimelineEditor.trimOverlay(id: id, edge: .trailing, by: MediaTime(seconds: 5), in: &project.timeline)
        var behind = try XCTUnwrap(project.timeline.overlays.first)
        behind.isBehindVideo = true
        try TimelineEditor.updateOverlay(behind, in: &project.timeline)
        XCTAssertEqual(project.timeline.overlays[0].duration.seconds, 4, accuracy: 0.001)

        let url = try await export(project)
        let through = try await color(of: url, atSeconds: 1, x: 0.5, y: 0.5)
        XCTAssertTrue(isWhite(through), "the picture should show through the removed green, got \(through)")
        let covered = try await color(of: url, atSeconds: 3, x: 0.5, y: 0.5)
        XCTAssertGreaterThan(covered.green, covered.red + 80, "the untouched clip should hide the picture, got \(covered)")
    }

    func testKeyframedPictureMovesInTheExport() async throws {
        var project = try store.create(name: "Move", canvas: .landscape16x9, frameRate: 30)
        _ = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        let picture = try await importWhitePicture(width: 100, height: 100, into: &project)

        let id = try TimelineEditor.addOverlay(
            .image(mediaID: picture.id), at: .zero, size: 0.2, in: &project.timeline
        )
        try TimelineEditor.setKeyframe(
            overlayID: id, at: .zero,
            state: OverlayState(centerX: 0.25, centerY: 0.5, size: 0.2, rotationDegrees: 0, opacity: 1),
            in: &project.timeline
        )
        try TimelineEditor.setKeyframe(
            overlayID: id, at: MediaTime(seconds: 2),
            state: OverlayState(centerX: 0.75, centerY: 0.5, size: 0.2, rotationDegrees: 0, opacity: 1),
            in: &project.timeline
        )

        let url = try await export(project)
        SampleExports.keep(url, as: "03-animated-picture-720p")
        let early = try await (
            left: color(of: url, atSeconds: 0.1, x: 0.25, y: 0.5),
            right: color(of: url, atSeconds: 0.1, x: 0.75, y: 0.5)
        )
        XCTAssertTrue(isWhite(early.left), "the picture starts on the left, got \(early.left)")
        XCTAssertTrue(isBlue(early.right), "the right is still video at the start, got \(early.right)")

        let middle = try await color(of: url, atSeconds: 1, x: 0.5, y: 0.5)
        XCTAssertTrue(isWhite(middle), "half-way through it is in the middle, got \(middle)")

        let late = try await (
            left: color(of: url, atSeconds: 1.9, x: 0.25, y: 0.5),
            right: color(of: url, atSeconds: 1.9, x: 0.75, y: 0.5)
        )
        XCTAssertTrue(isBlue(late.left), "the left is video again at the end, got \(late.left)")
        XCTAssertTrue(isWhite(late.right), "the picture ends on the right, got \(late.right)")
    }

    func testSlowMoveZoomsInOverTheClip() async throws {
        // A wide video in a square canvas leaves black bars above and below.
        // Zooming to twice the size by the end makes it cover the square.
        var project = try store.create(name: "Push", canvas: .square1x1, frameRate: 30)
        _ = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        var clip = project.timeline.clips[0]
        clip.motion = ClipMotion(endZoom: 2, endOffsetX: 0, endOffsetY: 0)
        try TimelineEditor.updateClip(clip, in: &project.timeline)

        let url = try await export(project)
        let early = try await color(of: url, atSeconds: 0.1, x: 0.5, y: 0.05)
        XCTAssertTrue(isBlack(early), "a bar at the top at the start, got \(early)")
        let centre = try await color(of: url, atSeconds: 0.1, x: 0.5, y: 0.5)
        XCTAssertTrue(isBlue(centre))
        let late = try await color(of: url, atSeconds: 1.9, x: 0.5, y: 0.05)
        XCTAssertTrue(isBlue(late), "the video covers the top by the end, got \(late)")
    }

    /// Loudness (root mean square of 16-bit samples) of a stretch of the
    /// first audio track.
    private func loudness(of url: URL, from start: Double, to end: Double) async throws -> Double {
        let envelope = try await AudioAnalyzer.envelope(
            of: url, from: MediaTime(seconds: start), duration: MediaTime(seconds: end - start), windowSeconds: 0.05
        )
        guard !envelope.isEmpty else { return 0 }
        return Double(envelope.reduce(0, +)) / Double(envelope.count)
    }

    func testMusicDipsUnderAVoiceInTheExport() async throws {
        var project = try store.create(name: "Duck", canvas: .landscape16x9, frameRate: 30)
        let video = try await importClip("blue", red: 0, green: 0, blue: 255, into: &project)
        try TimelineEditor.append(TimelineEditor.makeClip(for: video), to: &project.timeline)
        XCTAssertEqual(project.timeline.duration.seconds, 4, accuracy: 0.001)

        let tone = try await MediaImporter.importAudio(
            at: try makeTone(named: "music.wav", seconds: 4) { _ in 0.5 },
            originalName: "music.wav", into: store.mediaDirectory(for: project.id)
        )
        project.media.append(tone)
        let musicID = try TimelineEditor.addAudio(media: tone, at: .zero, in: &project.timeline)
        try TimelineEditor.setAudioDucking(id: musicID, ducks: true, in: &project.timeline)

        // A voice clip from 1.5 s to 2.5 s, itself almost silent so only the
        // music is measured.
        let voiceID = try TimelineEditor.addAudio(media: tone, at: MediaTime(seconds: 1.5), in: &project.timeline)
        try TimelineEditor.trimAudio(
            id: voiceID, edge: .trailing, by: MediaTime(seconds: -1.5), mediaDuration: tone.duration, in: &project.timeline
        )
        try TimelineEditor.setAudioVolume(id: voiceID, volume: 0.01, in: &project.timeline)
        try TimelineEditor.setAudioRole(id: voiceID, role: .voice, in: &project.timeline)
        let voice = try XCTUnwrap(project.timeline.audioClips.first { $0.id == voiceID })
        XCTAssertEqual(voice.end.seconds, 2.5, accuracy: 0.001)

        let url = try await export(project)
        SampleExports.keep(url, as: "04-music-dips-under-voice-720p")
        let before = try await loudness(of: url, from: 0.4, to: 0.9)
        let under = try await loudness(of: url, from: 1.8, to: 2.2)
        let after = try await loudness(of: url, from: 3.1, to: 3.6)
        XCTAssertGreaterThan(before, 0.1, "the music should be heard, got \(before)")
        XCTAssertLessThan(under, before * 0.5, "the music should dip under the voice: \(under) against \(before)")
        XCTAssertGreaterThan(under, before * 0.1, "dipped, not silenced: \(under) against \(before)")
        XCTAssertGreaterThan(after, before * 0.7, "the music should come back: \(after) against \(before)")
    }

    func testSilenceIsFoundInARealSoundFile() async throws {
        // One second of tone, a second and a half of silence, one of tone.
        let url = try makeTone(named: "pause.wav", seconds: 3.5) { time in
            time < 1 || time >= 2.5 ? 0.5 : 0
        }
        let envelope = try await AudioAnalyzer.envelope(
            of: url, from: .zero, duration: MediaTime(seconds: 3.5), windowSeconds: 0.05
        )
        XCTAssertEqual(Double(envelope.count), 70, accuracy: 2)
        let found = SilenceDetector.silences(envelope: envelope, windowSeconds: 0.05)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.start ?? 0, 1.15, accuracy: 0.11)
        XCTAssertEqual(found.first?.end ?? 0, 2.35, accuracy: 0.11)

        // And only the asked-for stretch is read.
        let part = try await AudioAnalyzer.envelope(
            of: url, from: MediaTime(seconds: 1.5), duration: MediaTime(seconds: 0.5), windowSeconds: 0.05
        )
        XCTAssertEqual(Double(part.count), 10, accuracy: 2)
        XCTAssertLessThan(part.max() ?? 1, 0.01)
    }

    func testOneStretchOfSoundIsCopiedOutForRecognition() async throws {
        let url = try makeTone(named: "speech.wav", seconds: 3) { _ in 0.5 }
        let piece = try await AudioAnalyzer.extractAudio(
            of: url, from: MediaTime(seconds: 0.5), duration: MediaTime(seconds: 1.5)
        )
        defer { try? FileManager.default.removeItem(at: piece) }
        let asset = AVURLAsset(url: piece)
        let duration = try await asset.load(.duration)
        XCTAssertEqual(duration.seconds, 1.5, accuracy: 0.15)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(tracks.count, 1)
    }
}
