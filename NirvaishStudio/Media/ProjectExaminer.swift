import AVFoundation
import CoreGraphics
import Foundation

/// Turns one picture into the numbers Edit Doctor's rules use. Plain
/// arithmetic on grey values, so the tests can feed it pictures they draw.
enum FrameMeasurer {
    /// Draws the picture in grey, no larger than `maxDimension` on its
    /// longer side, and measures that.
    static func measure(_ image: CGImage, maxDimension: Int = 640) -> FrameMeasure? {
        let longer = max(image.width, image.height)
        guard longer > 0 else { return nil }
        let scale = min(1, Double(maxDimension) / Double(longer))
        let width = max(Int((Double(image.width) * scale).rounded()), 2)
        let height = max(Int((Double(image.height) * scale).rounded()), 2)
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        return measure(grey: pixels, width: width, height: height)
    }

    /// `pixels` holds one grey value per point, row after row.
    static func measure(grey pixels: [UInt8], width: Int, height: Int) -> FrameMeasure? {
        guard width > 1, height > 1, pixels.count >= width * height else { return nil }
        var sum = 0.0
        var squares = 0.0
        // How many neighbouring pairs differ by each amount.
        var steps = [Int](repeating: 0, count: 256)
        var stepCount = 0
        for y in 0..<height {
            let row = y * width
            for x in 0..<width {
                let value = Int(pixels[row + x])
                sum += Double(value)
                squares += Double(value * value)
                if x + 1 < width {
                    steps[abs(value - Int(pixels[row + x + 1]))] += 1
                    stepCount += 1
                }
                if y + 1 < height {
                    steps[abs(value - Int(pixels[row + width + x]))] += 1
                    stepCount += 1
                }
            }
        }
        let count = Double(width * height)
        let mean = sum / count
        let variance = max(squares / count - mean * mean, 0)
        // The step that only the strongest 1 in 100 pairs exceed.
        var remaining = stepCount / 100
        var edge = 0
        for step in stride(from: 255, through: 0, by: -1) {
            remaining -= steps[step]
            if remaining < 0 {
                edge = step
                break
            }
        }
        return FrameMeasure(
            brightness: mean / 255, spread: variance.squareRoot() / 255, detail: Double(edge) / 255
        )
    }
}

/// Reads a project's files to gather what Edit Doctor's rules need. Nothing
/// is changed and nothing leaves the phone.
enum ProjectExaminer {
    /// Clips beyond this many are not measured, to keep the check quick.
    static let clipLimit = 24
    /// At most this much of each clip's sound is listened to.
    static let soundSeconds = 120.0
    /// Where in a clip frames are looked at, as shares of its length.
    static let framePositions = [0.2, 0.5, 0.8]

    static func facts(for project: Project, mediaDirectory: URL) async -> DoctorFacts {
        var facts = DoctorFacts()
        let files = FileManager.default
        for item in project.media {
            let safe = MediaItem.isSafeFileName(item.fileName)
            if !safe || !files.fileExists(atPath: mediaDirectory.appendingPathComponent(item.fileName).path) {
                facts.missingMediaIDs.insert(item.id)
            }
        }
        let storage = ExportService.storageFigures(project: project, mediaDirectory: mediaDirectory)
        facts.storageNeeded = storage.needed
        facts.storageAvailable = storage.available

        let clips = project.timeline.clips
        facts.unmeasuredClips = max(clips.count - clipLimit, 0)
        for clip in clips.prefix(clipLimit) {
            if Task.isCancelled { break }
            guard let item = project.mediaItem(for: clip), !facts.missingMediaIDs.contains(item.id) else { continue }
            let url = mediaDirectory.appendingPathComponent(item.fileName)
            var measure = ClipMeasure()
            measure.frames = await frames(of: clip, item: item, url: url)
            if item.hasAudio, !clip.isFreezeFrame {
                let used = min(sourceSeconds(of: clip, item: item), soundSeconds)
                if used > 0 {
                    measure.sound = try? await AudioAnalyzer.measure(
                        of: url, from: clip.sourceStart, duration: MediaTime(seconds: used)
                    )
                }
            }
            facts.clips[clip.id] = measure
        }
        return facts
    }

    /// How much of the file the clip plays, in seconds.
    static func sourceSeconds(of clip: Clip, item: MediaItem) -> Double {
        guard !clip.isFreezeFrame else { return 0 }
        let wanted = clip.duration.seconds * clip.speed
        let available = (item.duration - clip.sourceStart).seconds
        return max(min(wanted, available), 0)
    }

    private static func frames(of clip: Clip, item: MediaItem, url: URL) async -> [FrameMeasure] {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        // The nearest frame within half a second is as good, and quicker.
        let tolerance = CMTime(value: 30_000, timescale: MediaTime.timescale)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let length = sourceSeconds(of: clip, item: item)
        let seconds: [Double] = length > 0
            ? framePositions.map { clip.sourceStart.seconds + length * $0 }
            : [clip.sourceStart.seconds]
        var result: [FrameMeasure] = []
        for second in seconds {
            if Task.isCancelled { break }
            let time = MediaTime(seconds: second).clamped(.zero, item.duration).cmTime
            guard let image = try? await generator.image(at: time).image,
                  let measure = FrameMeasurer.measure(image) else { continue }
            result.append(measure)
        }
        return result
    }
}
