import CoreImage
import Foundation
import ImageIO
import UIKit

/// Turns titles and pictures into images placed on the frame. The same code
/// feeds the preview and the export, and tells the editor how large an
/// overlay is so its selection box matches what is rendered.
enum OverlayRenderer {
    /// Shared by overlay rasterising and the frame compositor.
    static let ciContext = CIContext(options: [.cacheIntermediates: false])

    private final class ImageBox {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static let cache: NSCache<NSString, ImageBox> = {
        let cache = NSCache<NSString, ImageBox>()
        cache.countLimit = 80
        return cache
    }()

    // MARK: Text

    private struct TextLayout {
        let attributed: NSAttributedString
        let textSize: CGSize
        let padding: CGFloat

        var totalSize: CGSize {
            CGSize(width: textSize.width + padding * 2, height: textSize.height + padding * 2)
        }
    }

    /// Lays text out with the system font. Core Text picks the right font for
    /// each script, so Devanagari (Marathi, Hindi) is shaped with its
    /// conjuncts and matras rather than drawn letter by letter.
    private static func layout(_ style: TextStyle, fontSize: CGFloat, maxWidth: CGFloat) -> TextLayout {
        let size = max(fontSize, 4)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping

        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size, weight: style.isBold ? .bold : .regular),
            .foregroundColor: UIColor(
                red: style.color.red, green: style.color.green, blue: style.color.blue, alpha: style.color.alpha
            ),
            .paragraphStyle: paragraph,
        ]
        if style.hasShadow {
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.7)
            shadow.shadowOffset = CGSize(width: 0, height: size * 0.04)
            shadow.shadowBlurRadius = size * 0.12
            attributes[.shadow] = shadow
        }
        let text = style.text.isEmpty ? " " : style.text
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let bounds = attributed.boundingRect(
            with: CGSize(width: max(maxWidth, size), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return TextLayout(
            attributed: attributed,
            textSize: CGSize(width: ceil(bounds.width), height: ceil(bounds.height)),
            padding: ceil(size * 0.3)
        )
    }

    static func textPixelSize(_ style: TextStyle, fontSize: CGFloat, maxWidth: CGFloat) -> CGSize {
        layout(style, fontSize: fontSize, maxWidth: maxWidth).totalSize
    }

    static func textImage(_ style: TextStyle, fontSize: CGFloat, maxWidth: CGFloat) -> CGImage? {
        let key = "text|\(style.text)|\(style.color.red),\(style.color.green),\(style.color.blue),\(style.color.alpha)|\(style.isBold)|\(style.hasBackground)|\(style.hasShadow)|\(Int(fontSize.rounded()))|\(Int(maxWidth.rounded()))" as NSString
        if let hit = cache.object(forKey: key) {
            return hit.image
        }
        let layout = layout(style, fontSize: fontSize.rounded(), maxWidth: maxWidth.rounded())
        let total = layout.totalSize
        guard total.width >= 1, total.height >= 1 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: total, format: format).image { _ in
            if style.hasBackground {
                UIColor.black.withAlphaComponent(0.6).setFill()
                UIBezierPath(
                    roundedRect: CGRect(origin: .zero, size: total),
                    cornerRadius: layout.padding * 0.7
                ).fill()
            }
            layout.attributed.draw(
                with: CGRect(x: layout.padding, y: layout.padding, width: layout.textSize.width, height: layout.textSize.height),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
        }
        guard let cgImage = image.cgImage else { return nil }
        cache.setObject(ImageBox(cgImage), forKey: key)
        return cgImage
    }

    // MARK: Pictures

    /// The picture file scaled to `targetWidth` pixels, upright.
    static func scaledImage(at url: URL, targetWidth: CGFloat) -> CGImage? {
        let width = max(targetWidth.rounded(), 2)
        let key = "image|\(url.path)|\(Int(width))" as NSString
        if let hit = cache.object(forKey: key) {
            return hit.image
        }
        guard let source = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
              source.extent.width > 0, source.extent.height > 0 else { return nil }
        let scale = width / source.extent.width
        let scaled = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = ciContext.createCGImage(scaled, from: scaled.extent.integral) else { return nil }
        cache.setObject(ImageBox(cgImage), forKey: key)
        return cgImage
    }

    // MARK: Placement

    /// Size of the overlay in pixels on a frame of `renderSize`, before rotation.
    static func pixelSize(of overlay: Overlay, project: Project, renderSize: CGSize) -> CGSize {
        switch overlay.content {
        case .text(let style):
            return textPixelSize(
                style,
                fontSize: (CGFloat(overlay.size) * renderSize.height).rounded(),
                maxWidth: (renderSize.width * 0.9).rounded()
            )
        case .image(let mediaID):
            let width = max((CGFloat(overlay.size) * renderSize.width).rounded(), 2)
            guard let item = project.mediaItem(id: mediaID), item.pixelWidth > 0, item.pixelHeight > 0 else {
                return CGSize(width: width, height: width)
            }
            return CGSize(width: width, height: width * CGFloat(item.pixelHeight) / CGFloat(item.pixelWidth))
        }
    }

    /// The overlay as a Core Image image already in its place on the frame
    /// (Core Image coordinates: origin at the bottom-left).
    static func positionedImage(
        for overlay: Overlay, project: Project, mediaDirectory: URL, renderSize: CGSize
    ) -> CIImage? {
        let cgImage: CGImage?
        switch overlay.content {
        case .text(let style):
            cgImage = textImage(
                style,
                fontSize: CGFloat(overlay.size) * renderSize.height,
                maxWidth: renderSize.width * 0.9
            )
        case .image(let mediaID):
            guard let item = project.mediaItem(id: mediaID) else { return nil }
            cgImage = scaledImage(
                at: mediaDirectory.appendingPathComponent(item.fileName),
                targetWidth: CGFloat(overlay.size) * renderSize.width
            )
        }
        guard let cgImage else { return nil }

        var image = CIImage(cgImage: cgImage)
        let extent = image.extent
        let centerX = CGFloat(overlay.centerX) * renderSize.width
        let centerY = (1 - CGFloat(overlay.centerY)) * renderSize.height
        // Core Image's y axis points up, so a clockwise turn is a negative angle.
        let radians = -CGFloat(overlay.rotationDegrees) * .pi / 180
        let transform = CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
            .concatenating(CGAffineTransform(rotationAngle: radians))
            .concatenating(CGAffineTransform(translationX: centerX, y: centerY))
        image = image.transformed(by: transform)

        if overlay.opacity < 1 {
            image = image.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(max(overlay.opacity, 0))),
            ])
        }
        return image
    }
}
