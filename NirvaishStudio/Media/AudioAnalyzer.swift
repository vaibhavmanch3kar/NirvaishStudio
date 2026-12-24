import AVFoundation
import Foundation

enum AudioAnalyzerError: LocalizedError {
    case noAudio
    case unreadable

    var errorDescription: String? {
        switch self {
        case .noAudio: return "That clip has no sound to look at."
        case .unreadable: return "The sound of that clip could not be read."
        }
    }
}

/// Reads sound off a file to measure it. Everything happens on the phone.
enum AudioAnalyzer {
    /// Loudness (0 to 1) of consecutive windows of one stretch of a file.
    static func envelope(
        of url: URL, from start: MediaTime, duration: MediaTime, windowSeconds: Double = 0.05
    ) async throws -> [Float] {
        try await measure(of: url, from: start, duration: duration, windowSeconds: windowSeconds).levels
    }

    /// The loudness of consecutive windows, and the share of samples that
    /// sit at the very top of the scale, where a recording that was too
    /// loud is cut off.
    static func measure(
        of url: URL, from start: MediaTime, duration: MediaTime, windowSeconds: Double = 0.05
    ) async throws -> SoundMeasure {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw AudioAnalyzerError.noAudio
        }
        let descriptions = try await track.load(.formatDescriptions)
        guard let basic = descriptions.first?.audioStreamBasicDescription, basic.mSampleRate > 0 else {
            throw AudioAnalyzerError.unreadable
        }
        // Samples come back at the file's own rate, channels interleaved.
        let channels = Int(max(basic.mChannelsPerFrame, 1))
        let perWindow = max(Int(basic.mSampleRate * windowSeconds), 1) * channels

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: start.cmTime, duration: duration.cmTime)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        guard reader.canAdd(output) else { throw AudioAnalyzerError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? AudioAnalyzerError.unreadable }

        var result: [Float] = []
        var sum = 0.0
        var count = 0
        var total = 0
        var atLimit = 0
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0 else { continue }
            var bytes = [UInt8](repeating: 0, count: length)
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &bytes)
            bytes.withUnsafeBytes { raw in
                for sample in raw.bindMemory(to: Int16.self) {
                    let value = Double(sample) / 32_768
                    sum += value * value
                    count += 1
                    total += 1
                    if sample >= 32_760 || sample <= -32_760 { atLimit += 1 }
                    if count == perWindow {
                        result.append(Float((sum / Double(count)).squareRoot()))
                        sum = 0
                        count = 0
                    }
                }
            }
        }
        if count > perWindow / 2 {
            result.append(Float((sum / Double(count)).squareRoot()))
        }
        guard reader.status != .failed else { throw reader.error ?? AudioAnalyzerError.unreadable }
        return SoundMeasure(
            levels: result, windowSeconds: windowSeconds,
            clippedShare: total > 0 ? Double(atLimit) / Double(total) : 0
        )
    }

    /// Copies one stretch of a file's sound into a temporary file, for speech
    /// recognition. The caller deletes it.
    static func extractAudio(of url: URL, from start: MediaTime, duration: MediaTime) async throws -> URL {
        let asset = AVURLAsset(url: url)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else {
            throw AudioAnalyzerError.noAudio
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw AudioAnalyzerError.unreadable
        }
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("speech-\(UUID().uuidString).m4a")
        session.outputURL = output
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(start: start.cmTime, duration: duration.cmTime)
        await session.export()
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: output)
            throw session.error ?? AudioAnalyzerError.unreadable
        }
        return output
    }
}
