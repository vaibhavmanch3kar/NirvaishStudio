import AVFoundation
import Foundation

enum ExportResolution: Int, CaseIterable, Identifiable, Sendable {
    case p480 = 480
    case p720 = 720
    case p1080 = 1080
    case p2160 = 2160

    var id: Int { rawValue }
    /// Length of the frame's shorter side in pixels.
    var shortSide: Int { rawValue }

    var title: String {
        switch self {
        case .p480: return "480p"
        case .p720: return "720p"
        case .p1080: return "1080p"
        case .p2160: return "4K"
        }
    }
}

enum ExportCodec: String, CaseIterable, Identifiable, Sendable {
    case h264
    case hevc

    var id: String { rawValue }

    var title: String {
        switch self {
        case .h264: return "H.264"
        case .hevc: return "HEVC"
        }
    }

    var presetName: String {
        switch self {
        case .h264: return AVAssetExportPresetHighestQuality
        case .hevc: return AVAssetExportPresetHEVCHighestQuality
        }
    }
}

enum ExportContainer: String, CaseIterable, Identifiable, Sendable {
    case mp4
    case mov

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }

    var fileType: AVFileType {
        switch self {
        case .mp4: return .mp4
        case .mov: return .mov
        }
    }
}

struct ExportSettings: Equatable, Sendable {
    static let frameRates = [24, 25, 30, 50, 60]

    var resolution: ExportResolution = .p1080
    var frameRate: Int = 30
    var codec: ExportCodec = .h264
    var container: ExportContainer = .mp4
}

enum ExportError: LocalizedError {
    case unsupported(String)
    case insufficientStorage(neededMB: Int, availableMB: Int)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unsupported(let detail):
            return detail
        case .insufficientStorage(let needed, let available):
            return "There is not enough free storage to export. About \(needed) MB is needed and \(available) MB is free."
        case .failed(let detail):
            return "The export did not finish. \(detail)"
        }
    }
}

/// Facts read back from a finished file, used to show the user what they got
/// and by the automated tests to check the export independently.
struct ExportedFileInfo: Equatable, Sendable {
    var durationSeconds: Double
    var width: Int
    var height: Int
    var frameRate: Double
    var hasAudio: Bool
    var fileSizeBytes: Int64
}

enum ExportService {
    static var exportsDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
    }

    /// Renders the project to a video file and returns where it was written.
    /// Cancelling the calling task cancels the export and throws
    /// `CancellationError`.
    static func export(
        project: Project,
        mediaDirectory: URL,
        settings: ExportSettings,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let size = project.canvas.renderSize(shortSide: settings.resolution.shortSide)
        let built = try await CompositionBuilder.build(
            project: project,
            mediaDirectory: mediaDirectory,
            renderSize: size,
            frameRate: settings.frameRate
        )

        guard let session = AVAssetExportSession(asset: built.asset, presetName: settings.codec.presetName) else {
            throw ExportError.unsupported("This device cannot export with \(settings.codec.title).")
        }
        guard session.supportedFileTypes.contains(settings.container.fileType) else {
            throw ExportError.unsupported("This device cannot write \(settings.container.title) files with \(settings.codec.title).")
        }

        try checkStorage(project: project, mediaDirectory: mediaDirectory)

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: exportsDirectory, withIntermediateDirectories: true)
        let outputURL = exportsDirectory.appendingPathComponent(
            "\(fileName(for: project))-\(settings.resolution.title).\(settings.container.rawValue)"
        )
        try? fileManager.removeItem(at: outputURL)

        session.outputURL = outputURL
        session.outputFileType = settings.container.fileType
        session.videoComposition = built.videoComposition
        session.audioMix = built.audioMix
        // Keeps voices at their natural pitch when a clip's speed is changed.
        session.audioTimePitchAlgorithm = .spectral
        session.shouldOptimizeForNetworkUse = true

        let progressTask = Task { @MainActor in
            while !Task.isCancelled {
                onProgress(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        defer { progressTask.cancel() }

        await withTaskCancellationHandler {
            await session.export()
        } onCancel: {
            session.cancelExport()
        }

        switch session.status {
        case .completed:
            await onProgress(1)
            return outputURL
        case .cancelled:
            try? fileManager.removeItem(at: outputURL)
            throw CancellationError()
        default:
            try? fileManager.removeItem(at: outputURL)
            throw ExportError.failed(session.error?.localizedDescription ?? "No reason was reported.")
        }
    }

    /// Reads the finished file back from disk.
    static func inspect(_ url: URL) async throws -> ExportedFileInfo {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let duration = try await asset.load(.duration)
        guard let video = try await asset.loadTracks(withMediaType: .video).first else {
            throw ExportError.failed("The exported file contains no video.")
        }
        let (naturalSize, transform, frameRate) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let oriented = CGRect(origin: .zero, size: naturalSize).applying(transform)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ExportedFileInfo(
            durationSeconds: duration.seconds,
            width: Int(abs(oriented.width).rounded()),
            height: Int(abs(oriented.height).rounded()),
            frameRate: Double(frameRate),
            hasAudio: !audioTracks.isEmpty,
            fileSizeBytes: Int64(fileSize)
        )
    }

    /// Deletes files left behind by earlier exports.
    static func clearExports() {
        try? FileManager.default.removeItem(at: exportsDirectory)
    }

    static func exportsSizeBytes() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: exportsDirectory, includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        return files.reduce(Int64(0)) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    /// The free space an export is asked to have, and what is free now (nil
    /// when the phone does not say). Edit Doctor shows the same figures the
    /// export goes by.
    static func storageFigures(project: Project, mediaDirectory: URL) -> (needed: Int64, available: Int64?) {
        let usedMediaIDs = Set(project.timeline.clips.map(\.mediaID))
        var sourceBytes: Int64 = 0
        for item in project.media where usedMediaIDs.contains(item.id) {
            let url = mediaDirectory.appendingPathComponent(item.fileName)
            sourceBytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        let values = try? FileManager.default.temporaryDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        return (sourceBytes + 100 * 1_048_576, values?.volumeAvailableCapacityForImportantUsage)
    }

    // MARK: Private

    /// A rough guard, not a size prediction: the export is refused when free
    /// space is below the combined size of the source files in use plus a
    /// margin. The real output size depends on the encoder.
    private static func checkStorage(project: Project, mediaDirectory: URL) throws {
        let (needed, free) = storageFigures(project: project, mediaDirectory: mediaDirectory)
        guard let available = free else { return }
        if available < needed {
            throw ExportError.insufficientStorage(
                neededMB: Int(needed / 1_048_576),
                availableMB: Int(available / 1_048_576)
            )
        }
    }

    private static func fileName(for project: Project) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = String(project.name.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "-")
        return cleaned.isEmpty ? "Nirvaish-Studio" : cleaned
    }
}
