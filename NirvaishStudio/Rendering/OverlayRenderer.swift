import CoreImage
import Foundation
import ImageIO
import Metal
import UIKit

/// Turns titles and pictures into images placed on the frame. The same code
/// feeds the preview and the export, and tells the editor how large an
/// overlay is so its selection box matches what is rendered.
enum OverlayRenderer {
    /// Shared by overlay rasterising and the frame compositor.
    /// Drawn on the graphics chip where there is one. Intermediate results
    /// are not kept, because every video frame is different.
    static let ciContext: CIContext = {
        let options: [CIContextOption: Any] = [.cacheIntermediates: false]
        if let device = MTLCreateSystemDefaultDevice() {
            return CIContext(mtlDevice: device, options: options)
        }
        return CIContext(options: options)
    }()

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
        switch style.alignment {
        case .leading: paragraph.alignment = .left
        case .center: paragraph.alignment = .center
        case .trailing: paragraph.alignment = .right
        }
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = size * CGFloat(style.lineSpacing)

        var attributes: [NSAttributedString.Key: Any] = [
            .font: font(for: style, size: size),
            .foregroundColor: UIColor(
                red: style.color.red, green: style.color.green, blue: style.color.blue, alpha: style.color.alpha
            ),
            .paragraphStyle: paragraph,
        ]
        if style.isItalic {
            attributes[.obliqueness] = 0.2
        }
        if style.letterSpacing != 0 {
            attributes[.kern] = size * CGFloat(style.letterSpacing)
        }
        if style.outline > 0 {
            // A negative width draws the line and keeps the letter filled.
            // The width is a percentage of the letter size.
            attributes[.strokeWidth] = -(1.5 + 4.5 * min(style.outline, 1))
            attributes[.strokeColor] = style.outlineIsLight ? UIColor.white : UIColor.black
        }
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
            // Room for the shadow, the lean of slanted letters and the outline.
            padding: ceil(size * (style.isItalic || style.outline > 0 ? 0.36 : 0.3))
        )
    }

    /// Apple's system face in the chosen design. A design that is missing
    /// falls back to the standard face.
    private static func font(for style: TextStyle, size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: style.isBold ? .bold : .regular)
        let design: UIFontDescriptor.SystemDesign
        switch style.face {
        case .standard: return base
        case .rounded: design = .rounded
        case .serif: design = .serif
        case .mono: design = .monospaced
        }
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    static func textPixelSize(_ style: TextStyle, fontSize: CGFloat, maxWidth: CGFloat) -> CGSize {
        layout(style, fontSize: fontSize, maxWidth: maxWidth).totalSize
    }

    static func textImage(_ style: TextStyle, fontSize: CGFloat, maxWidth: CGFloat) -> CGImage? {
        let key = "text|\(style.text)|\(style.color.red),\(style.color.green),\(style.color.blue),\(style.color.alpha)|\(style.isBold)|\(style.hasBackground)|\(style.hasShadow)|\(style.face.rawValue)|\(style.isItalic)|\(style.alignment.rawValue)|\(style.outline)|\(style.letterSpacing)|\(style.lineSpacing)|\(Int(fontSize.rounded()))|\(Int(maxWidth.rounded()))" as NSString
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

    /// The size an overlay is rasterised at. An animated overlay is drawn
    /// once at the largest size it reaches and scaled down for each frame,
    /// so it stays sharp and each frame only costs a transform.
    static func referenceSize(of overlay: Overlay) -> Double {
        overlay.isAnimated ? overlay.largestSize : overlay.size
    }

    /// Size of the overlay in pixels on a frame of `renderSize`, before rotation.
    static func pixelSize(of overlay: Overlay, project: Project, renderSize: CGSize) -> CGSize {
        let reference = referenceSize(of: overlay)
        let factor = reference > 0 ? CGFloat(overlay.size / reference) : 1
        let full: CGSize
        switch overlay.content {
        case .text(let style):
            full = textPixelSize(
                style,
                fontSize: (CGFloat(reference) * renderSize.height).rounded(),
                maxWidth: (renderSize.width * 0.9).rounded()
            )
        case .image(let mediaID), .video(let mediaID):
            let width = max((CGFloat(reference) * renderSize.width).rounded(), 2)
            if let item = project.mediaItem(id: mediaID), item.pixelWidth > 0, item.pixelHeight > 0 {
                full = CGSize(width: width, height: width * CGFloat(item.pixelHeight) / CGFloat(item.pixelWidth))
            } else {
                full = CGSize(width: width, height: width)
            }
        }
        return CGSize(width: full.width * factor, height: full.height * factor)
    }

    /// The overlay drawn at its reference size and centred on the origin,
    /// ready to be placed. Pictures have their green screen applied here.
    static func baseImage(
        for overlay: Overlay, project: Project, mediaDirectory: URL, renderSize: CGSize
    ) -> CIImage? {
        let reference = CGFloat(referenceSize(of: overlay))
        let cgImage: CGImage?
        switch overlay.content {
        case .text(let style):
            cgImage = textImage(style, fontSize: reference * renderSize.height, maxWidth: renderSize.width * 0.9)
        case .image(let mediaID):
            guard let item = project.mediaItem(id: mediaID) else { return nil }
            cgImage = scaledImage(
                at: mediaDirectory.appendingPathComponent(item.fileName),
                targetWidth: reference * renderSize.width
            )
        case .video:
            // A video's picture changes every frame: see `videoBase`.
            return nil
        }
        guard let cgImage else { return nil }
        var image = CIImage(cgImage: cgImage)
        if !overlay.isText, let key = overlay.chromaKey {
            image = ChromaKeyRenderer.apply(key, to: image)
        }
        let extent = image.extent
        return image.transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY))
    }

    /// One frame of a video placed on top: turned upright, with its green
    /// screen applied, scaled to `targetWidth` pixels and centred on the
    /// origin, ready to be placed like a picture.
    static func videoBase(
        _ frame: CIImage, source: CompositionBuilder.OverlayVideoSource, chromaKey: ChromaKey?, targetWidth: CGFloat
    ) -> CIImage {
        var image = frame
        if let chromaKey {
            image = ChromaKeyRenderer.apply(chromaKey, to: image)
        }
        // The file's own rotation, moved so the upright picture starts at
        // the corner, in AVFoundation's top-left coordinates.
        let oriented = CGRect(origin: .zero, size: source.naturalSize).applying(source.preferredTransform)
        guard oriented.width > 0, oriented.height > 0 else { return image }
        let upright = source.preferredTransform
            .concatenating(CGAffineTransform(translationX: -oriented.minX, y: -oriented.minY))
        image = image.transformed(by: FrameCompositor.coreImageTransform(
            upright, sourceHeight: image.extent.height, renderHeight: oriented.height
        ))
        let scale = max(targetWidth, 2) / oriented.width
        let extent = image.extent
        return image
            .transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

    /// Puts a base image on the frame as `state` says (Core Image
    /// coordinates: origin at the bottom-left).
    static func place(
        _ base: CIImage, state: OverlayState, referenceSize: Double, renderSize: CGSize
    ) -> CIImage {
        let centerX = CGFloat(state.centerX) * renderSize.width
        let centerY = (1 - CGFloat(state.centerY)) * renderSize.height
        // Core Image's y axis points up, so a clockwise turn is a negative angle.
        let radians = -CGFloat(state.rotationDegrees) * .pi / 180
        let factor = referenceSize > 0 ? CGFloat(state.size / referenceSize) : 1
        var transform = CGAffineTransform.identity
        if abs(factor - 1) > 0.0001 {
            transform = transform.concatenating(CGAffineTransform(scaleX: factor, y: factor))
        }
        transform = transform
            .concatenating(CGAffineTransform(rotationAngle: radians))
            .concatenating(CGAffineTransform(translationX: centerX, y: centerY))
        var image = base.transformed(by: transform)
        if state.opacity < 1 {
            image = image.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(max(state.opacity, 0))),
            ])
        }
        return image
    }

    /// The overlay as a Core Image image already in its place on the frame,
    /// as its own values say (keyframes are not looked at).
    static func positionedImage(
        for overlay: Overlay, project: Project, mediaDirectory: URL, renderSize: CGSize
    ) -> CIImage? {
        guard let base = baseImage(
            for: overlay, project: project, mediaDirectory: mediaDirectory, renderSize: renderSize
        ) else { return nil }
        return place(base, state: overlay.baseState, referenceSize: referenceSize(of: overlay), renderSize: renderSize)
    }
}
