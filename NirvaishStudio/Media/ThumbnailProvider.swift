import AVFoundation
import UIKit

/// Makes small still frames for the timeline and the home screen, lazily and
/// off the main thread. The cache is bounded, and iOS empties it on its own
/// under memory pressure.
actor ThumbnailProvider {
    static let shared = ThumbnailProvider()

    private let cache = NSCache<NSString, UIImage>()
    private var generators: [String: AVAssetImageGenerator] = [:]

    init() {
        cache.countLimit = 400
    }

    /// A frame near `seconds`. Times are rounded to a quarter second so that
    /// zooming the timeline reuses frames instead of decoding new ones.
    func image(for url: URL, atSeconds seconds: Double, maxDimension: CGFloat = 160) async -> UIImage? {
        let quantized = (max(seconds, 0) * 4).rounded() / 4
        let key = "\(url.path)|\(quantized)|\(Int(maxDimension))" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        let generator = generator(for: url, maxDimension: maxDimension)
        do {
            let time = CMTime(seconds: quantized, preferredTimescale: 600)
            let cgImage = try await generator.image(at: time).image
            let image = UIImage(cgImage: cgImage)
            cache.setObject(image, forKey: key)
            return image
        } catch {
            return nil
        }
    }

    private func generator(for url: URL, maxDimension: CGFloat) -> AVAssetImageGenerator {
        let key = "\(url.path)|\(Int(maxDimension))"
        if let existing = generators[key] {
            return existing
        }
        if generators.count > 24 {
            generators.removeAll()
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
        // A nearby frame is fine for a thumbnail and far cheaper to decode.
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generators[key] = generator
        return generator
    }
}
