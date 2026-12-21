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
    static func build(
        project: Project,
        mediaDirectory: URL,
        renderSize: PixelSize,
        frameRate: Int
    ) async throws -> BuiltComposition {
        let clips = project.timeline.clips
        guard !clips.isEmpty else { throw CompositionError.emptyTimeline }

        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw CompositionError.cannotCreateTrack
        }
        var audioTrack: AVMutableCompositionTrack?

        let targetSize = CGSize(width: renderSize.width, height: renderSize.height)
        var instructions: [AVMutableVideoCompositionInstruction] = []
        var volumeChanges: [(time: CMTime, volume: Float)] = []
        var assets: [UUID: AVURLAsset] = [:]
        var cursor = CMTime.zero

        for clip in clips {
            try Task.checkCancellation()

            guard let item = project.mediaItem(for: clip) else {
                throw CompositionError.missingMedia("a clip")
            }
            let url = mediaDirectory.appendingPathComponent(item.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw CompositionError.missingMedia(item.originalName)
            }
            let asset: AVURLAsset
            if let cached = assets[item.id] {
                asset = cached
            } else {
                asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
                assets[item.id] = asset
            }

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
                    if audioTrack == nil {
                        audioTrack = composition.addMutableTrack(
                            withMediaType: .audio,
                            preferredTrackID: kCMPersistentTrackID_Invalid
                        )
                    }
                    let audioStart = cursor + (audioRange.start - range.start)
                    try audioTrack?.insertTimeRange(audioRange, of: sourceAudio, at: audioStart)
                    volumeChanges.append((audioStart, Float(clip.volume)))
                }
            }

            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
            layer.setTransform(
                fitTransform(naturalSize: naturalSize, preferredTransform: preferredTransform, renderSize: targetSize),
                at: cursor
            )
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: cursor, duration: range.duration)
            instruction.layerInstructions = [layer]
            instructions.append(instruction)

            cursor = cursor + range.duration
        }

        guard cursor > .zero, !instructions.isEmpty else { throw CompositionError.emptyTimeline }

        let videoComposition = AVMutableVideoComposition()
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
        if let audioTrack {
            let parameters = AVMutableAudioMixInputParameters(track: audioTrack)
            for change in volumeChanges {
                parameters.setVolume(change.volume, at: change.time)
            }
            let mix = AVMutableAudioMix()
            mix.inputParameters = [parameters]
            audioMix = mix
        }

        return BuiltComposition(
            asset: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            duration: cursor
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
