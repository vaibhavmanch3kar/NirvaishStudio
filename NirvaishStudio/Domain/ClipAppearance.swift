import Foundation

/// How a clip's picture is placed in the canvas.
struct ClipFraming: Codable, Equatable, Sendable {
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
        /// The whole picture is visible; empty space stays black.
        case fit
        /// The picture covers the canvas; what does not fit is cropped.
        case fill

        var id: String { rawValue }
        var title: String { self == .fit ? "Fit" : "Fill" }
    }

    var mode: Mode = .fit
    /// Extra enlargement on top of fit or fill. 1 is none.
    var zoom: Double = 1
    /// Shift of the picture as a fraction of the canvas. Positive is right
    /// and down.
    var offsetX: Double = 0
    var offsetY: Double = 0
    /// Clockwise quarter turns, 0 to 3.
    var quarterTurns: Int = 0
    var isMirrored: Bool = false

    static let zoomRange: ClosedRange<Double> = 1...4
    static let offsetRange: ClosedRange<Double> = -1...1

    var isDefault: Bool { self == ClipFraming() }

    func clamped() -> ClipFraming {
        var copy = self
        copy.zoom = min(max(zoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        copy.offsetX = min(max(offsetX, -1), 1)
        copy.offsetY = min(max(offsetY, -1), 1)
        copy.quarterTurns = ((quarterTurns % 4) + 4) % 4
        return copy
    }
}

/// Ready-made colour looks. Each is one of Apple's built-in Core Image
/// filters, so no third-party effect assets are involved.
enum FilterPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case mono
    case noir
    case vivid
    case faded
    case retro
    case cool
    case warm
    case sepia

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .mono: return "Mono"
        case .noir: return "Noir"
        case .vivid: return "Vivid"
        case .faded: return "Faded"
        case .retro: return "Retro"
        case .cool: return "Cool"
        case .warm: return "Warm"
        case .sepia: return "Sepia"
        }
    }

    /// Name of the Core Image filter, if the look uses one.
    var coreImageName: String? {
        switch self {
        case .none: return nil
        case .mono: return "CIPhotoEffectMono"
        case .noir: return "CIPhotoEffectNoir"
        case .vivid: return "CIPhotoEffectChrome"
        case .faded: return "CIPhotoEffectFade"
        case .retro: return "CIPhotoEffectInstant"
        case .cool: return "CIPhotoEffectProcess"
        case .warm: return "CIPhotoEffectTransfer"
        case .sepia: return "CISepiaTone"
        }
    }
}

/// Colour look and adjustments of a clip. The defaults change nothing.
struct ClipLook: Codable, Equatable, Sendable {
    var filter: FilterPreset = .none
    /// -0.5 darker to 0.5 brighter.
    var brightness: Double = 0
    /// 0.5 flat to 1.5 punchy.
    var contrast: Double = 1
    /// 0 grey to 2 very colourful.
    var saturation: Double = 1
    /// Stops of exposure, -2 to 2.
    var exposure: Double = 0
    /// -1 cooler (bluer) to 1 warmer (more orange).
    var temperature: Double = 0
    /// 0 none to 1 strong.
    var sharpness: Double = 0
    /// 0 none to 1 strong darkening of the corners.
    var vignette: Double = 0

    var isDefault: Bool { self == ClipLook() }

    func clamped() -> ClipLook {
        var copy = self
        copy.brightness = min(max(brightness, -0.5), 0.5)
        copy.contrast = min(max(contrast, 0.5), 1.5)
        copy.saturation = min(max(saturation, 0), 2)
        copy.exposure = min(max(exposure, -2), 2)
        copy.temperature = min(max(temperature, -1), 1)
        copy.sharpness = min(max(sharpness, 0), 1)
        copy.vignette = min(max(vignette, 0), 1)
        return copy
    }
}

enum TransitionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case crossfade
    case fadeBlack
    case fadeWhite
    case slide
    case wipe
    case zoom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .crossfade: return "Crossfade"
        case .fadeBlack: return "Fade through black"
        case .fadeWhite: return "Fade through white"
        case .slide: return "Slide"
        case .wipe: return "Wipe"
        case .zoom: return "Zoom"
        }
    }
}

/// How a clip takes over from the clip before it. For the length of the
/// transition both clips play at once, so the project gets shorter by that
/// much.
struct ClipTransition: Codable, Equatable, Sendable {
    var kind: TransitionKind
    var duration: MediaTime

    static let durationRange: ClosedRange<Double> = 0.2...2
    static let defaultDuration = MediaTime(seconds: 0.5)
}

/// Lines drawn over the preview (never exported) that show where apps cover
/// the picture with their own buttons and captions.
enum SafeGuide: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    /// Vertical short-video apps: keep clear of the top, the bottom and the
    /// right-hand button column.
    case shortVideo
    /// A plain margin all round.
    case titleSafe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "No guide"
        case .shortVideo: return "Short-video safe area"
        case .titleSafe: return "Title-safe margin"
        }
    }

    /// Margins as fractions of the canvas: top, bottom, left, right. These
    /// are conservative working margins, not figures published by any app.
    var insets: (top: Double, bottom: Double, left: Double, right: Double) {
        switch self {
        case .none: return (0, 0, 0, 0)
        case .shortVideo: return (0.12, 0.22, 0.05, 0.15)
        case .titleSafe: return (0.05, 0.05, 0.05, 0.05)
        }
    }
}

/// A ready-made starting point for a kind of video. Choosing one creates an
/// ordinary project with these settings; everything stays editable.
struct CreatorPreset: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let canvas: CanvasPreset
    let frameRate: Int
    let guide: SafeGuide
    /// Style given to new titles in the project.
    let textStyle: TextStyle
    /// Look given to each video as it is added.
    let look: ClipLook
    /// Transition placed between videos as they are added.
    let transition: TransitionKind?
    let exportResolution: Int
    let exportFrameRate: Int

    private static func style(_ color: RGBAColor = .white, box: Bool = false, bold: Bool = true) -> TextStyle {
        TextStyle(text: "", color: color, isBold: bold, hasBackground: box, hasShadow: !box)
    }

    private static let gold = RGBAColor(red: 1.00, green: 0.84, blue: 0.20)

    static let all: [CreatorPreset] = [
        CreatorPreset(
            id: "reels", title: "Instagram Reel", detail: "9:16, 30 fps, safe area for captions and buttons",
            canvas: .portrait9x16, frameRate: 30, guide: .shortVideo,
            textStyle: style(), look: ClipLook(), transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "shorts", title: "YouTube Short", detail: "9:16, 30 fps, safe area for captions and buttons",
            canvas: .portrait9x16, frameRate: 30, guide: .shortVideo,
            textStyle: style(), look: ClipLook(), transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "youtube", title: "YouTube video", detail: "16:9, 30 fps, title-safe margin",
            canvas: .landscape16x9, frameRate: 30, guide: .titleSafe,
            textStyle: style(), look: ClipLook(), transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "square", title: "Instagram square post", detail: "1:1, 30 fps",
            canvas: .square1x1, frameRate: 30, guide: .titleSafe,
            textStyle: style(), look: ClipLook(), transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "portraitPost", title: "Instagram portrait post", detail: "4:5, 30 fps",
            canvas: .portrait4x5, frameRate: 30, guide: .titleSafe,
            textStyle: style(), look: ClipLook(), transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "status", title: "WhatsApp Status", detail: "9:16, 30 fps, 720p export to keep files small",
            canvas: .portrait9x16, frameRate: 30, guide: .shortVideo,
            textStyle: style(box: true), look: ClipLook(), transition: nil, exportResolution: 720, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "jewellery", title: "Jewellery showcase", detail: "4:5, crisp and bright, slow crossfades, gold titles",
            canvas: .portrait4x5, frameRate: 30, guide: .titleSafe,
            textStyle: style(gold),
            look: ClipLook(brightness: 0.03, contrast: 1.1, saturation: 1.1, sharpness: 0.4),
            transition: .crossfade, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "handmade", title: "Handmade product promo", detail: "9:16, warm colours, boxed titles",
            canvas: .portrait9x16, frameRate: 30, guide: .shortVideo,
            textStyle: style(box: true),
            look: ClipLook(saturation: 1.15, temperature: 0.25),
            transition: .slide, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "diy", title: "DIY tutorial", detail: "16:9, clear boxed step titles, plain cuts",
            canvas: .landscape16x9, frameRate: 30, guide: .titleSafe,
            textStyle: style(box: true),
            look: ClipLook(contrast: 1.05, sharpness: 0.3),
            transition: nil, exportResolution: 1080, exportFrameRate: 30
        ),
        CreatorPreset(
            id: "marathiStory", title: "Marathi storytelling", detail: "9:16, soft faded look, fades through black",
            canvas: .portrait9x16, frameRate: 25, guide: .shortVideo,
            textStyle: style(box: true),
            look: ClipLook(filter: .faded, vignette: 0.4),
            transition: .fadeBlack, exportResolution: 1080, exportFrameRate: 25
        ),
        CreatorPreset(
            id: "audiobook", title: "Audiobook visual", detail: "16:9, calm darkened picture for long narration",
            canvas: .landscape16x9, frameRate: 24, guide: .titleSafe,
            textStyle: style(bold: false),
            look: ClipLook(brightness: -0.08, saturation: 0.8, vignette: 0.6),
            transition: .crossfade, exportResolution: 1080, exportFrameRate: 24
        ),
        CreatorPreset(
            id: "memories", title: "Family memories", detail: "16:9, warm retro look, crossfades",
            canvas: .landscape16x9, frameRate: 30, guide: .titleSafe,
            textStyle: style(gold),
            look: ClipLook(filter: .warm, vignette: 0.3),
            transition: .crossfade, exportResolution: 1080, exportFrameRate: 30
        ),
    ]

    static func find(_ id: String?) -> CreatorPreset? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }
}
