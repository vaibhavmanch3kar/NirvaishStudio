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
    /// the same clips.
    static let videoTrackID: CMPersistentTrackID = 1
    static let clipAudioTrackID: CMPersistentTrackID = 2
    static let firstExtraAudioTrackID: CMPersistentTrackID = 3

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
        let clips = project.timeline.clips
        guard !clips.isEmpty else { throw CompositionError.emptyTimeline }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: videoTrackID) else {
            throw CompositionError.cannotCreateTrack
        }
        var clipAudioTrack: AVMutableCompositionTrack?

        let targetSize = CGSize(width: renderSize.width, height: renderSize.height)
        var segments: [(range: CMTimeRange, transform: CGAffineTransform)] = []
        var volumeChanges: [(time: CMTime, volume: Float)] = []
        var assets: [UUID: AVURLAsset] = [:]
        var cursor = CMTime.zero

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
        for clip in clips {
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

            // Never ask for more than the source really has.
            let requested = CMTimeRange(start: clip.sourceStart.cmTime, duration: clip.duration.cmTime)
            let range = requested.intersection(sourceRange)
            guard range.isValid, !range.isEmpty, range.duration > .zero else { continue }

            try videoTrack.insertTimeRange(range, of: sourceVideo, at: cursor)

            if !clip.isMuted, clip.volume > 0,
               let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first {
                let audioSourceRange = try await sourceAudio.load(.timeRange)
                let audioRange = range.intersection(audioSourceRange)
                if audioRange.isValid, !audioRange.isEmpty, audioRange.duration > .zero {
                    if clipAudioTrack == nil {
                        clipAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: clipAudioTrackID)
                    }
                    let audioStart = cursor + (audioRange.start - range.start)
                    try clipAudioTrack?.insertTimeRange(audioRange, of: sourceAudio, at: audioStart)
                    volumeChanges.append((audioStart, Float(clip.volume)))
                }
            }

            segments.append((
                CMTimeRange(start: cursor, duration: range.duration),
                fitTransform(naturalSize: naturalSize, preferredTransform: preferredTransform, renderSize: targetSize)
            ))
            cursor = cursor + range.duration
        }

        let total = cursor
        guard total > .zero, !segments.isEmpty else { throw CompositionError.emptyTimeline }

        var mixParameters: [AVMutableAudioMixInputParameters] = []
        if let clipAudioTrack {
            let parameters = AVMutableAudioMixInputParameters(track: clipAudioTrack)
            for change in volumeChanges {
                parameters.setVolume(change.volume, at: change.time)
            }
            mixParameters.append(parameters)
        }

        // Music and other added sound. Clips that overlap in time go on
        // separate composition tracks, whatever row they are shown on.
        var lanes: [AudioLane] = []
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

            let volume = Float(clip.volume)
            let half = CMTimeMultiplyByFloat64(range.duration, multiplier: 0.5)
            let fadeIn = min(clip.fadeIn.cmTime, half)
            let fadeOut = min(clip.fadeOut.cmTime, half)
            if fadeIn > .zero {
                lane.parameters.setVolumeRamp(
                    fromStartVolume: 0, toEndVolume: volume,
                    timeRange: CMTimeRange(start: start, duration: fadeIn)
                )
            } else {
                lane.parameters.setVolume(volume, at: start)
            }
            if fadeOut > .zero {
                lane.parameters.setVolumeRamp(
                    fromStartVolume: volume, toEndVolume: 0,
                    timeRange: CMTimeRange(start: end - fadeOut, duration: fadeOut)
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
                      let image = OverlayRenderer.positionedImage(
                          for: overlay, project: project, mediaDirectory: mediaDirectory, renderSize: targetSize
                      ) else { return nil }
                return RenderedOverlay(image: image, start: start, end: end)
            }

        let instructions = segments.map { segment in
            FrameInstruction(
                timeRange: segment.range,
                sourceTrackID: videoTrackID,
                sourceTransform: segment.transform,
                overlays: rendered.filter { $0.start < segment.range.end && segment.range.start < $0.end }
            )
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
        let orientedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let width = abs(orientedRect.width)
        let height = abs(orientedRect.height)
        guard width > 0, height > 0, renderSize.width > 0, renderSize.height > 0 else {
            return preferredTransform
        }
        let scale = min(renderSize.width / width, renderSize.height / height)
        let offsetX = (renderSize.width - width * scale) / 2
        let offsetY = (renderSize.height - height * scale) / 2
        return preferredTransform
            .concatenating(CGAffineTransform(translationX: -orientedRect.minX, y: -orientedRect.minY))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: offsetX, y: offsetY))
    }
}
