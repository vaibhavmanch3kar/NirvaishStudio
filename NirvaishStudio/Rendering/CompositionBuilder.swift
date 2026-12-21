import AVFoundation
import CoreGraphics
import Foundation

extension MediaTime {
    /// Converts from Core Media time, rounding to the project timescale.
    init(_ time: CMTime) {
        guard time.isNumeric else {
            self.init(ticks: 0)
            return
        }
        let converted = CMTimeConvertScale(time, timescale: MediaTime.timescale, method: .roundHalfAwayFromZero)
        self.init(ticks: converted.value)
    }

    var cmTime: CMTime {
        CMTime(value: ticks, timescale: MediaTime.timescale)
    }
}

enum CompositionError: LocalizedError {
    case emptyTimeline
    case missingMedia(String)
    case noVideoTrack(String)
    case cannotCreateTrack

    var errorDescription: String? {
        switch self {
        case .emptyTimeline:
            return "The timeline is empty."
        case .missingMedia(let name):
            return "The file for \(name) is missing from this project. Delete the clip and import the video again."
        case .noVideoTrack(let name):
            return "\(name) no longer contains readable video."
        case .cannotCreateTrack:
            return "The video could not be assembled on this device."
        }
    }
}

/// Everything AVFoundation needs to play or export a timeline.
struct BuiltComposition {
    let asset: AVMutableComposition
    let videoComposition: AVMutableVideoComposition
    let audioMix: AVMutableAudioMix?
    let duration: CMTime
}

/// Turns the editing model into an AVFoundation composition.
///
/// The preview player and the exporter both call `build`, with different
/// frame sizes, so what is exported is assembled by the same code as what was
/// previewed.
enum CompositionBuilder {
    /// Fixed track ids, so a video composition built for one version of the
    /// timeline stays valid for a player item made from another version with
    /// the same clips. Clips alternate between two video tracks (and two
    /// audio tracks) so neighbours can play at once during a transition.
    static let videoTrackIDs: [CMPersistentTrackID] = [1, 2]
    static let clipAudioTrackIDs: [CMPersistentTrackID] = [3, 4]
    static let firstExtraAudioTrackID: CMPersistentTrackID = 5

    private final class AudioLane {
        let track: AVMutableCompositionTrack
        let parameters: AVMutableAudioMixInputParameters
        var end: CMTime = .zero

        init(track: AVMutableCompositionTrack) {
            self.track = track
            self.parameters = AVMutableAudioMixInputParameters(track: track)
        }
    }

    static func build(
        project: Project,
        mediaDirectory: URL,
        renderSize: PixelSize,
        frameRate: Int
    ) async throws -> BuiltComposition {
        let timeline = project.timeline
        let clips = timeline.clips
        guard !clips.isEmpty else { throw CompositionError.emptyTimeline }
        let total = timeline.duration.cmTime
        guard total > .zero else { throw CompositionError.emptyTimeline }

        let composition = AVMutableComposition()
        var videoTracks: [AVMutableCompositionTrack] = []
        for trackID in videoTrackIDs.prefix(clips.count > 1 ? 2 : 1) {
            guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: trackID) else {
                throw CompositionError.cannotCreateTrack
            }
            videoTracks.append(track)
        }
        var clipAudio: [Int: AudioLane] = [:]

        let targetSize = CGSize(width: renderSize.width, height: renderSize.height)
        var layers: [FrameLayer] = []
        var assets: [UUID: AVURLAsset] = [:]

        func loadAsset(for item: MediaItem) throws -> AVURLAsset {
            if let cached = assets[item.id] { return cached }
            let url = mediaDirectory.appendingPathComponent(item.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw CompositionError.missingMedia(item.originalName)
            }
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            assets[item.id] = asset
            return asset
        }

        // The main video track, and the sound that belongs to its clips.
        for (index, clip) in clips.enumerated() {
            try Task.checkCancellation()

            guard let item = project.mediaItem(for: clip) else {
                throw CompositionError.missingMedia("a clip")
            }
            let asset = try loadAsset(for: item)
            guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first else {
                throw CompositionError.noVideoTrack(item.originalName)
            }
            let (naturalSize, preferredTransform, sourceRange) = try await sourceVideo.load(
                .naturalSize, .preferredTransform, .timeRange
            )
            let slot = index % videoTracks.count
            let start = timeline.startTime(ofClipAt: index).cmTime
            let duration = clip.duration.cmTime
            var layer = FrameLayer(
                trackID: videoTrackIDs[slot],
                transform: placementTransform(
                    naturalSize: naturalSize, preferredTransform: preferredTransform,
                    renderSize: targetSize, framing: clip.framing
                ),
                look: clip.look
            )
            if let motion = clip.motion {
                var endFraming = clip.framing
                endFraming.zoom = motion.endZoom
                endFraming.offsetX = motion.endOffsetX
                endFraming.offsetY = motion.endOffsetY
                layer.endTransform = placementTransform(
                    naturalSize: naturalSize, preferredTransform: preferredTransform,
                    renderSize: targetSize, framing: endFraming.clamped()
                )
            }
            layer.start = start
            layer.duration = duration
            layer.chromaKey = clip.chromaKey
            layers.append(layer)
            let speed = max(clip.speed, 0.01)

            // Never ask for more than the source really has.
            let requested = CMTimeRange(start: clip.sourceStart.cmTime, duration: clip.sourceDuration.cmTime)
            let range = requested.intersection(sourceRange)
            guard range.isValid, !range.isEmpty, range.duration > .zero else { continue }

            let videoTrack = videoTracks[slot]
            try videoTrack.insertTimeRange(range, of: sourceVideo, at: start)
            if range.duration != duration {
                // Speed changes, and sources a frame shorter than expected,
                // are stretched to the clip's exact length on the timeline.
                videoTrack.scaleTimeRange(CMTimeRange(start: start, duration: range.duration), toDuration: duration)
            }

            guard !clip.isMuted, clip.volume > 0,
                  let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first else { continue }
            let audioSourceRange = try await sourceAudio.load(.timeRange)
            let audioRange = range.intersection(audioSourceRange)
            guard audioRange.isValid, !audioRange.isEmpty, audioRange.duration > .zero else { continue }

            let lane: AudioLane
            if let existing = clipAudio[slot] {
                lane = existing
            } else {
                guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: clipAudioTrackIDs[slot]) else {
                    throw CompositionError.cannotCreateTrack
                }
                lane = AudioLane(track: track)
                clipAudio[slot] = lane
            }
            let lead = CMTimeMultiplyByFloat64(audioRange.start - range.start, multiplier: 1 / speed)
            let audioStart = start + lead
            let audioDuration = min(
                CMTimeMultiplyByFloat64(audioRange.duration, multiplier: 1 / speed),
                start + duration - audioStart
            )
            guard audioDuration > .zero else { continue }
            try lane.track.insertTimeRange(audioRange, of: sourceAudio, at: audioStart)
            if audioRange.duration != audioDuration {
                lane.track.scaleTimeRange(CMTimeRange(start: audioStart, duration: audioRange.duration), toDuration: audioDuration)
            }

            // Sound fades across a transition along with the picture.
            let volume = Float(clip.volume)
            let audioEnd = audioStart + audioDuration
            let fadeIn = min(timeline.overlap(beforeClipAt: index).cmTime, audioDuration)
            let fadeOut = min(timeline.overlap(beforeClipAt: index + 1).cmTime, audioDuration - fadeIn)
            if fadeIn > .zero {
                lane.parameters.setVolumeRamp(
                    fromStartVolume: 0, toEndVolume: volume,
                    timeRange: CMTimeRange(start: audioStart, duration: fadeIn)
                )
            } else {
                lane.parameters.setVolume(volume, at: audioStart)
            }
            if fadeOut > .zero {
                lane.parameters.setVolumeRamp(
                    fromStartVolume: volume, toEndVolume: 0,
                    timeRange: CMTimeRange(start: audioEnd - fadeOut, duration: fadeOut)
                )
            }
        }

        var mixParameters: [AVMutableAudioMixInputParameters] = clipAudio.keys.sorted().compactMap { clipAudio[$0]?.parameters }

        // Music and other added sound. Clips that overlap in time go on
        // separate composition tracks, whatever row they are shown on.
        var lanes: [AudioLane] = []
        let voiceRanges = AudioEnvelope.voiceRanges(in: project.timeline)
        for clip in project.timeline.audioClips.sorted(by: { $0.start < $1.start }) {
            try Task.checkCancellation()
            guard !clip.isMuted, clip.volume > 0 else { continue }
            guard let item = project.mediaItem(id: clip.mediaID) else {
                throw CompositionError.missingMedia("an audio clip")
            }
            let asset = try loadAsset(for: item)
            guard let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first else { continue }
            let sourceRange = try await sourceAudio.load(.timeRange)

            let start = clip.start.cmTime
            guard start < total else { continue }
            var range = CMTimeRange(start: clip.sourceStart.cmTime, duration: clip.duration.cmTime)
                .intersection(sourceRange)
            guard range.isValid, !range.isEmpty else { continue }
            if start + range.duration > total {
                range = CMTimeRange(start: range.start, duration: total - start)
            }
            guard range.duration > .zero else { continue }

            let lane: AudioLane
            if let free = lanes.first(where: { $0.end <= start }) {
                lane = free
            } else {
                let trackID = firstExtraAudioTrackID + CMPersistentTrackID(lanes.count)
                guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: trackID) else {
                    throw CompositionError.cannotCreateTrack
                }
                lane = AudioLane(track: track)
                lanes.append(lane)
            }
            try lane.track.insertTimeRange(range, of: sourceAudio, at: start)
            let end = start + range.duration
            lane.end = end

            // Volume, fades and the dip under a voice, as straight lines
            // between the moments where the loudness changes direction.
            let points = AudioEnvelope.points(for: clip, voiceRanges: voiceRanges)
                .filter { $0.time.cmTime <= end }
            if let first = points.first {
                lane.parameters.setVolume(Float(first.gain), at: start)
            }
            for (from, to) in zip(points, points.dropFirst()) {
                let rampStart = from.time.cmTime
                let rampEnd = min(to.time.cmTime, end)
                guard rampEnd > rampStart else { continue }
                lane.parameters.setVolumeRamp(
                    fromStartVolume: Float(from.gain), toEndVolume: Float(to.gain),
                    timeRange: CMTimeRange(start: rampStart, end: rampEnd)
                )
            }
        }
        mixParameters.append(contentsOf: lanes.map(\.parameters))

        // Titles and pictures, lowest row first so higher rows end up on top.
        let rendered: [RenderedOverlay] = project.timeline.overlays
            .sorted { $0.lane < $1.lane }
            .compactMap { overlay in
                let start = overlay.start.cmTime
                let end = min(overlay.end.cmTime, total)
                guard start < end,
                      let base = OverlayRenderer.baseImage(
                          for: overlay, project: project, mediaDirectory: mediaDirectory, renderSize: targetSize
                      ) else { return nil }
                return RenderedOverlay(overlay: overlay, base: base, renderSize: targetSize, start: start, end: end)
            }

        // One instruction for each transition and one for the rest of each clip.
        func overlays(in range: CMTimeRange) -> [RenderedOverlay] {
            rendered.filter { $0.start < range.end && range.start < $0.end }
        }
        var instructions: [FrameInstruction] = []
        for index in clips.indices {
            let start = timeline.startTime(ofClipAt: index).cmTime
            let end = start + clips[index].duration.cmTime
            let overlapIn = timeline.overlap(beforeClipAt: index).cmTime
            let overlapOut = timeline.overlap(beforeClipAt: index + 1).cmTime
            if index > 0, overlapIn > .zero, let kind = clips[index].transitionIn?.kind {
                let range = CMTimeRange(start: start, duration: overlapIn)
                instructions.append(FrameInstruction(
                    timeRange: range, layers: [layers[index - 1], layers[index]],
                    transition: kind, overlays: overlays(in: range)
                ))
            }
            let bodyStart = start + overlapIn
            let bodyEnd = end - overlapOut
            if bodyEnd > bodyStart {
                let range = CMTimeRange(start: bodyStart, end: bodyEnd)
                instructions.append(FrameInstruction(
                    timeRange: range, layers: [layers[index]], transition: nil, overlays: overlays(in: range)
                ))
            }
        }

        let videoComposition = AVMutableVideoComposition()
        videoComposition.customVideoCompositorClass = FrameCompositor.self
        videoComposition.renderSize = targetSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(frameRate, 1)))
        videoComposition.instructions = instructions
        // HDR policy for now: everything is rendered to standard dynamic range
        // (Rec. 709), so HDR phone footage is tone-mapped rather than clipped
        // or mixed unpredictably with SDR clips.
        videoComposition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        videoComposition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        videoComposition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2

        var audioMix: AVMutableAudioMix?
        if !mixParameters.isEmpty {
            let mix = AVMutableAudioMix()
            mix.inputParameters = mixParameters
            audioMix = mix
        }

        return BuiltComposition(
            asset: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            duration: total
        )
    }

    /// The transform that shows a source upright, scaled to fit inside the
    /// frame without cropping, and centred. Empty space stays black.
    static func fitTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform,
        renderSize: CGSize
    ) -> CGAffineTransform {
        placementTransform(
            naturalSize: naturalSize, preferredTransform: preferredTransform,
            renderSize: renderSize, framing: ClipFraming()
        )
    }

    /// The transform that puts a source in the frame the way its framing
    /// asks: upright, optionally mirrored and turned, scaled to fit or to
    /// fill, enlarged by its zoom and shifted by its offset. Coordinates have
    /// their origin at the top-left, as AVFoundation uses.
    static func placementTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform,
        renderSize: CGSize,
        framing: ClipFraming
    ) -> CGAffineTransform {
        var oriented = preferredTransform
        if framing.isMirrored {
            oriented = oriented.concatenating(CGAffineTransform(scaleX: -1, y: 1))
        }
        let turns = ((framing.quarterTurns % 4) + 4) % 4
        if turns != 0 {
            // With y pointing down, a positive angle turns clockwise.
            oriented = oriented.concatenating(CGAffineTransform(rotationAngle: CGFloat(turns) * .pi / 2))
        }
        let orientedRect = CGRect(origin: .zero, size: naturalSize).applying(oriented)
        let width = orientedRect.width
        let height = orientedRect.height
        guard width > 0, height > 0, renderSize.width > 0, renderSize.height > 0 else {
            return preferredTransform
        }
        let fit = min(renderSize.width / width, renderSize.height / height)
        let fill = max(renderSize.width / width, renderSize.height / height)
        let scale = (framing.mode == .fit ? fit : fill) * CGFloat(max(framing.zoom, 0.01))
        let offsetX = (renderSize.width - width * scale) / 2 + CGFloat(framing.offsetX) * renderSize.width
        let offsetY = (renderSize.height - height * scale) / 2 + CGFloat(framing.offsetY) * renderSize.height
        return oriented
            .concatenating(CGAffineTransform(translationX: -orientedRect.minX, y: -orientedRect.minY))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
    }
}
