import AVFoundation
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

enum MediaImportError: LocalizedError {
    case noVideoTrack(String)
    case unreadable(String, String)
    case emptyDuration(String)

    var errorDescription: String? {
        switch self {
        case .noVideoTrack(let name):
            return "\(name) has no video in it, so it cannot go on the video track."
        case .unreadable(let name, let detail):
            return "\(name) could not be read. \(detail)"
        case .emptyDuration(let name):
            return "\(name) has no playable length."
        }
    }
}

/// What the importer learned about a video file.
struct MediaInfo: Equatable {
    var duration: MediaTime
    var pixelWidth: Int
    var pixelHeight: Int
    var hasAudio: Bool
    var frameRate: Double
}

/// A video handed over by the Photos picker. The system exports it to a
/// temporary file; we copy that somewhere we control before the picker's own
/// copy disappears.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("picked-\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: destination)
            return PickedMovie(url: destination)
        }
    }
}

enum MediaImporter {
    /// Copies a video into the project's Media folder and reads its properties.
    /// The original file is never changed. If the file turns out not to be a
    /// usable video, the copy is removed again and an error is thrown.
    static func importVideo(at sourceURL: URL, originalName: String, into mediaDirectory: URL) async throws -> MediaItem {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)

        let id = UUID()
        let ext = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension.lowercased()
        let fileName = "\(id.uuidString).\(ext)"
        let destination = mediaDirectory.appendingPathComponent(fileName)

        // Files picked from the Files app are only readable inside this scope.
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        do {
            try fileManager.copyItem(at: sourceURL, to: destination)
        } catch {
            if scoped { sourceURL.stopAccessingSecurityScopedResource() }
            throw MediaImportError.unreadable(originalName, error.localizedDescription)
        }
        if scoped { sourceURL.stopAccessingSecurityScopedResource() }

        do {
            let info = try await inspect(url: destination, displayName: originalName)
            return MediaItem(
                id: id,
                fileName: fileName,
                originalName: originalName,
                duration: info.duration,
                pixelWidth: info.pixelWidth,
                pixelHeight: info.pixelHeight,
                hasAudio: info.hasAudio
            )
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    static func inspect(url: URL, displayName: String) async throws -> MediaInfo {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        do {
            let duration = try await asset.load(.duration)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let video = videoTracks.first else {
                throw MediaImportError.noVideoTrack(displayName)
            }
            guard duration.isNumeric, duration.seconds > 0 else {
                throw MediaImportError.emptyDuration(displayName)
            }
            let (naturalSize, transform, frameRate) = try await video.load(.naturalSize, .preferredTransform, .nominalFrameRate)
            let oriented = CGRect(origin: .zero, size: naturalSize).applying(transform)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            return MediaInfo(
                duration: MediaTime(duration),
                pixelWidth: Int(abs(oriented.width).rounded()),
                pixelHeight: Int(abs(oriented.height).rounded()),
                hasAudio: !audioTracks.isEmpty,
                frameRate: Double(frameRate)
            )
        } catch let error as MediaImportError {
            throw error
        } catch {
            throw MediaImportError.unreadable(displayName, error.localizedDescription)
        }
    }
}
