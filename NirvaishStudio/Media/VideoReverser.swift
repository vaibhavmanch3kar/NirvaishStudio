import AVFoundation
import CoreMedia
import Foundation

enum VideoReverserError: LocalizedError {
    case noVideo
    case nothingToReverse
    case cannotRead(String)
    case cannotWrite(String)

    var errorDescription: String? {
        switch self {
        case .noVideo:
            return "That clip has no picture to play backwards."
        case .nothingToReverse:
            return "That clip is too short to play backwards."
        case .cannotRead(let reason):
            return "The clip could not be read to play it backwards. \(reason)"
        case .cannotWrite(let reason):
            return "The backwards copy of the clip could not be written. \(reason)"
        }
    }
}

/// Writes a copy of one stretch of a video with its frames, and its sound,
/// in the opposite order.
///
/// A video file cannot simply be played backwards: each frame is stored as
/// the difference from the ones before it. So the stretch is decoded a short
/// piece at a time, starting from the end, and written out again. The
/// original file is not touched.
enum VideoReverser {
    /// Decoded frames held in memory at once, at most.
    private static let memoryBudget = 160 * 1024 * 1024
    private static let audioRate = 44_100.0
    private static let audioChannels = 2

    static func reverse(
        sourceURL: URL,
        range requested: CMTimeRange,
        to outputURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let asset = AVURLAsset(url: sourceURL, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoReverserError.noVideo
        }
        let (naturalSize, preferredTransform, frameRate, trackRange, dataRate) = try await videoTrack.load(
            .naturalSize, .preferredTransform, .nominalFrameRate, .timeRange, .estimatedDataRate
        )
        let range = requested.intersection(trackRange)
        guard range.isValid, range.duration > .zero else { throw VideoReverserError.nothingToReverse }
        let width = max(Int(naturalSize.width.rounded()), 2)
        let height = max(Int(naturalSize.height.rounded()), 2)
        let fps = Double(frameRate > 1 ? frameRate : 30)
        let fallbackFrame = CMTime(seconds: 1 / fps, preferredTimescale: 60_000)

        try? FileManager.default.removeItem(at: outputURL)
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        } catch {
            throw VideoReverserError.cannotWrite(error.localizedDescription)
        }
        // At least as many bits as the source used, so the copy does not
        // look worse than the original.
        let bitRate = max(Int(dataRate * 1.25), width * height * 4)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitRate],
        ])
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = preferredTransform
        let pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        guard writer.canAdd(videoInput) else { throw VideoReverserError.cannotWrite("The picture could not be set up.") }
        writer.add(videoInput)

        // The sound, turned round in memory before anything is written.
        var sound = try await reversedSound(of: asset, range: range)
        var audioInput: AVAssetWriterInput?
        if !sound.isEmpty {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: audioRate,
                AVNumberOfChannelsKey: audioChannels,
                AVEncoderBitRateKey: 128_000,
            ])
            input.expectsMediaDataInRealTime = false
            if writer.canAdd(input) {
                writer.add(input)
                audioInput = input
            } else {
                sound = []
            }
        }

        guard writer.startWriting() else {
            throw VideoReverserError.cannotWrite(writer.error?.localizedDescription ?? "The file could not be started.")
        }
        writer.startSession(atSourceTime: .zero)

        // The file writer keeps picture and sound in step: it stops taking
        // one while it waits for the other. So nothing here ever waits for
        // one of them without offering the other. All the sound is already
        // in memory, so it is handed over whenever the writer will take it.
        var soundIndex = 0
        var soundFinished = audioInput == nil

        /// Hands over sound that starts before `time`, for as long as the
        /// writer takes it. Never waits.
        func offerSound(upTo time: CMTime) throws {
            guard let audioInput, !soundFinished else { return }
            while soundIndex < sound.count, audioInput.isReadyForMoreMediaData {
                let buffer = sound[soundIndex]
                guard CMSampleBufferGetPresentationTimeStamp(buffer) < time else { return }
                guard audioInput.append(buffer) else {
                    throw VideoReverserError.cannotWrite(writer.error?.localizedDescription ?? "The sound could not be added.")
                }
                soundIndex += 1
            }
            if soundIndex >= sound.count {
                // Closed as soon as it is all written, so the writer stops
                // waiting for more.
                audioInput.markAsFinished()
                soundFinished = true
            }
        }

        /// Waits until `input` takes more, offering sound meanwhile.
        func waitUntilReady(_ input: AVAssetWriterInput) async throws {
            let deadline = Date().addingTimeInterval(120)
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                if writer.status == .failed || writer.status == .cancelled {
                    throw VideoReverserError.cannotWrite(writer.error?.localizedDescription ?? "Writing stopped.")
                }
                if input !== audioInput {
                    try offerSound(upTo: .positiveInfinity)
                }
                if Date() > deadline {
                    throw VideoReverserError.cannotWrite("The device stopped accepting frames.")
                }
                try await Task.sleep(nanoseconds: 5_000_000)
            }
        }

        do {
            let bytesPerFrame = max(width * height * 3 / 2, 1)
            let framesPerWindow = min(max(memoryBudget / bytesPerFrame, 4), 90)
            let window = CMTime(seconds: Double(framesPerWindow) / fps, preferredTimescale: 60_000)
            var windowEnd = range.end
            var lastWritten = CMTime(value: -1, timescale: 60_000)

            while windowEnd > range.start {
                try Task.checkCancellation()
                let windowStart = max(range.start, windowEnd - window)

                // Decode this piece forwards.
                let reader: AVAssetReader
                do {
                    reader = try AVAssetReader(asset: asset)
                } catch {
                    throw VideoReverserError.cannotRead(error.localizedDescription)
                }
                let output = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: [
                    kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
                ])
                output.alwaysCopiesSampleData = false
                guard reader.canAdd(output) else { throw VideoReverserError.cannotRead("The picture could not be decoded.") }
                reader.add(output)
                reader.timeRange = CMTimeRange(start: windowStart, end: windowEnd)
                guard reader.startReading() else {
                    throw VideoReverserError.cannotRead(reader.error?.localizedDescription ?? "Reading could not start.")
                }
                var frames: [(time: CMTime, duration: CMTime, buffer: CVPixelBuffer)] = []
                while let sample = output.copyNextSampleBuffer() {
                    let time = CMSampleBufferGetPresentationTimeStamp(sample)
                    guard time >= windowStart, time < windowEnd,
                          let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
                    let length = CMSampleBufferGetDuration(sample)
                    frames.append((time, length.isNumeric && length > .zero ? length : fallbackFrame, buffer))
                }
                if reader.status == .failed {
                    throw VideoReverserError.cannotRead(reader.error?.localizedDescription ?? "Reading stopped.")
                }

                // Write it backwards: the frame that ended last comes first.
                for frame in frames.sorted(by: { $0.time > $1.time }) {
                    var time = range.end - min(frame.time + frame.duration, range.end)
                    if time <= lastWritten {
                        time = lastWritten + CMTime(value: 1, timescale: 60_000)
                    }
                    try await waitUntilReady(videoInput)
                    guard adaptor.append(frame.buffer, withPresentationTime: time) else {
                        throw VideoReverserError.cannotWrite(writer.error?.localizedDescription ?? "A frame could not be added.")
                    }
                    lastWritten = time
                    // A little ahead of the picture, which is what the
                    // writer asks for.
                    try offerSound(upTo: time + CMTime(value: 1, timescale: 1))
                }
                frames.removeAll()

                let written = range.end - windowStart
                progress(min(max(written.seconds / range.duration.seconds, 0), 1))
                windowEnd = windowStart
            }

            // With the picture closed the writer waits only for sound.
            videoInput.markAsFinished()
            while let audioInput, !soundFinished {
                try await waitUntilReady(audioInput)
                try offerSound(upTo: .positiveInfinity)
            }
            writer.endSession(atSourceTime: range.duration)
            await writer.finishWriting()
            guard writer.status == .completed else {
                throw VideoReverserError.cannotWrite(writer.error?.localizedDescription ?? "The file could not be finished.")
            }
        } catch {
            if writer.status == .writing {
                writer.cancelWriting()
            }
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }

    /// The sound of `range`, last sample first, cut into buffers ready to be
    /// written. Empty when the file has no sound there.
    private static func reversedSound(of asset: AVURLAsset, range: CMTimeRange) async throws -> [CMSampleBuffer] {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return [] }
        let trackRange = try await track.load(.timeRange)
        let audioRange = range.intersection(trackRange)
        guard audioRange.isValid, audioRange.duration > .zero else { return [] }

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw VideoReverserError.cannotRead(error.localizedDescription)
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: audioRate,
            AVNumberOfChannelsKey: audioChannels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ])
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        reader.timeRange = audioRange
        guard reader.startReading() else { return [] }

        var samples = Data()
        while let buffer = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0 else { continue }
            var piece = Data(count: length)
            let status = piece.withUnsafeMutableBytes { pointer -> OSStatus in
                guard let base = pointer.baseAddress else { return -1 }
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: base)
            }
            if status == noErr {
                samples.append(piece)
            }
        }
        guard reader.status != .failed else { return [] }

        // One frame is a left and a right sample of two bytes each. Whole
        // frames change places; the bytes inside a frame keep their order.
        let bytesPerFrame = 2 * audioChannels
        let soundFrames = samples.count / bytesPerFrame
        guard soundFrames > 0 else { return [] }
        // If the sound stops before the picture does, the backwards copy
        // begins with that much silence, so sound and picture stay together
        // and the writer is never left waiting for sound.
        let lead = max(.zero, range.end - audioRange.end)
        let silentFrames = min(Int((lead.seconds * audioRate).rounded()), Int(audioRate) * 3600)
        let frameCount = silentFrames + soundFrames
        var reversed = Data(count: frameCount * bytesPerFrame)
        samples.withUnsafeBytes { (from: UnsafeRawBufferPointer) in
            reversed.withUnsafeMutableBytes { (to: UnsafeMutableRawBufferPointer) in
                guard let source = from.baseAddress, let destination = to.baseAddress else { return }
                for frame in 0..<soundFrames {
                    let origin = (soundFrames - 1 - frame) * bytesPerFrame
                    destination.advanced(by: (silentFrames + frame) * bytesPerFrame)
                        .copyMemory(from: source.advanced(by: origin), byteCount: bytesPerFrame)
                }
            }
        }
        // The forwards copy is no longer needed.
        samples = Data()

        var description = AudioStreamBasicDescription(
            mSampleRate: audioRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: UInt32(bytesPerFrame),
            mFramesPerPacket: 1,
            mBytesPerFrame: UInt32(bytesPerFrame),
            mChannelsPerFrame: UInt32(audioChannels),
            mBitsPerChannel: 16,
            mReserved: 0
        )
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault, asbd: &description, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format
        ) == noErr, let format else { return [] }

        var buffers: [CMSampleBuffer] = []
        let framesPerBuffer = 8_192
        var position = 0
        while position < frameCount {
            let count = min(framesPerBuffer, frameCount - position)
            let byteCount = count * bytesPerFrame
            var block: CMBlockBuffer?
            guard CMBlockBufferCreateWithMemoryBlock(
                allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount,
                blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
                dataLength: byteCount, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
            ) == kCMBlockBufferNoErr, let block else { break }
            let copied = reversed.withUnsafeBytes { pointer -> OSStatus in
                guard let base = pointer.baseAddress else { return -1 }
                return CMBlockBufferReplaceDataBytes(
                    with: base.advanced(by: position * bytesPerFrame), blockBuffer: block,
                    offsetIntoDestination: 0, dataLength: byteCount
                )
            }
            guard copied == kCMBlockBufferNoErr else { break }
            var sample: CMSampleBuffer?
            let time = CMTime(value: CMTimeValue(position), timescale: CMTimeScale(audioRate))
            guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
                sampleCount: count, presentationTimeStamp: time, packetDescriptions: nil,
                sampleBufferOut: &sample
            ) == noErr, let sample else { break }
            buffers.append(sample)
            position += count
        }
        return buffers
    }
}
