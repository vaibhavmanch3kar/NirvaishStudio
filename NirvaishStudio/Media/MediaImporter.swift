import AVFoundation
import CoreTransferable
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum MediaImportError: LocalizedError {
    case noVideoTrack(String)
    case unreadable(String, String)
    case emptyDuration(String)
    case noAudioTrack(String)
    case notAnImage(String)

    var errorDescription: String? {
        switch self {
        case .noVideoTrack(let name):
            return "\(name) has no video in it, so it cannot go on the video track."
        case .unreadable(let name, let detail):
            return "\(name) could not be read. \(detail)"
        case .emptyDuration(let name):
            return "\(name) has no playable length."
        case .noAudioTrack(let name):
            return "\(name) has no sound in it."
        case .notAnImage(let name):
            return "\(name) is not a picture this app can read."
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
    /// Copies a file into the project's Media folder under a new name. The
    /// original is never changed.
    private static func copyIntoProject(
        _ sourceURL: URL, originalName: String, defaultExtension: String, mediaDirectory: URL
    ) throws -> (id: UUID, fileName: String, url: URL) {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let id = UUID()
        let ext = sourceURL.pathExtension.isEmpty ? defaultExtension : sourceURL.pathExtension.lowercased()
        let fileName = "\(id.uuidString).\(ext)"
        let destination = mediaDirectory.appendingPathComponent(fileName)

        // Files picked from the Files app are only readable inside this scope.
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { sourceURL.stopAccessingSecurityScopedResource() }
        }
        do {
            try fileManager.copyItem(at: sourceURL, to: destination)
        } catch {
            throw MediaImportError.unreadable(originalName, error.localizedDescription)
        }
        return (id, fileName, destination)
    }

    /// Imports a video. If the file turns out not to be a usable video, the
    /// copy is removed again and an error is thrown.
    static func importVideo(at sourceURL: URL, originalName: String, into mediaDirectory: URL) async throws -> MediaItem {
        let copy = try copyIntoProject(sourceURL, originalName: originalName, defaultExtension: "mov", mediaDirectory: mediaDirectory)
        do {
            let info = try await inspect(url: copy.url, displayName: originalName)
            return MediaItem(
                id: copy.id,
                fileName: copy.fileName,
                originalName: originalName,
                duration: info.duration,
                pixelWidth: info.pixelWidth,
                pixelHeight: info.pixelHeight,
                hasAudio: info.hasAudio,
                kind: .video
            )
        } catch {
            try? FileManager.default.removeItem(at: copy.url)
            throw error
        }
    }

    /// Imports a sound file (or the sound of a video file) for an audio row.
    static func importAudio(at sourceURL: URL, originalName: String, into mediaDirectory: URL) async throws -> MediaItem {
        let copy = try copyIntoProject(sourceURL, originalName: originalName, defaultExtension: "m4a", mediaDirectory: mediaDirectory)
        do {
            let asset = AVURLAsset(url: copy.url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            let duration: CMTime
            let audioTracks: [AVAssetTrack]
            do {
                duration = try await asset.load(.duration)
                audioTracks = try await asset.loadTracks(withMediaType: .audio)
            } catch {
                throw MediaImportError.unreadable(originalName, error.localizedDescription)
            }
            guard !audioTracks.isEmpty else { throw MediaImportError.noAudioTrack(originalName) }
            guard duration.isNumeric, duration.seconds > 0 else { throw MediaImportError.emptyDuration(originalName) }
            return MediaItem(
                id: copy.id,
                fileName: copy.fileName,
                originalName: originalName,
                duration: MediaTime(duration),
                pixelWidth: 0,
                pixelHeight: 0,
                hasAudio: true,
                kind: .audio
            )
        } catch {
            try? FileManager.default.removeItem(at: copy.url)
            throw error
        }
    }

    /// Imports a picture (JPEG, HEIC, PNG with or without transparency).
    static func importImage(at sourceURL: URL, originalName: String, into mediaDirectory: URL) async throws -> MediaItem {
        let copy = try copyIntoProject(sourceURL, originalName: originalName, defaultExtension: "jpg", mediaDirectory: mediaDirectory)
        guard let source = CGImageSourceCreateWithURL(copy.url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0, height > 0 else {
            try? FileManager.default.removeItem(at: copy.url)
            throw MediaImportError.notAnImage(originalName)
        }
        // Orientations 5 to 8 mean the picture is stored on its side.
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let sideways = (5...8).contains(orientation)
        return MediaItem(
            id: copy.id,
            fileName: copy.fileName,
            originalName: originalName,
            duration: .zero,
            pixelWidth: sideways ? height : width,
            pixelHeight: sideways ? width : height,
            hasAudio: false,
            kind: .image
        )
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
