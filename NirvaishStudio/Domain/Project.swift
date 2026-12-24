import Foundation

/// Pixel dimensions of a rendered frame.
struct PixelSize: Equatable, Sendable {
    var width: Int
    var height: Int
}

/// Canvas shapes offered when a project is created.
enum CanvasPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case landscape16x9
    case portrait9x16
    case square1x1
    case portrait4x5
    case portrait3x4
    case landscape4x3
    case cinematic21x9

    var id: String { rawValue }

    /// Width and height of the aspect ratio.
    var ratio: (width: Int, height: Int) {
        switch self {
        case .landscape16x9: return (16, 9)
        case .portrait9x16: return (9, 16)
        case .square1x1: return (1, 1)
        case .portrait4x5: return (4, 5)
        case .portrait3x4: return (3, 4)
        case .landscape4x3: return (4, 3)
        case .cinematic21x9: return (21, 9)
        }
    }

    var aspect: Double {
        Double(ratio.width) / Double(ratio.height)
    }

    var title: String {
        switch self {
        case .landscape16x9: return "16:9"
        case .portrait9x16: return "9:16"
        case .square1x1: return "1:1"
        case .portrait4x5: return "4:5"
        case .portrait3x4: return "3:4"
        case .landscape4x3: return "4:3"
        case .cinematic21x9: return "21:9"
        }
    }

    var subtitle: String {
        switch self {
        case .landscape16x9: return "YouTube video"
        case .portrait9x16: return "Reels, Shorts, WhatsApp Status"
        case .square1x1: return "Instagram square post"
        case .portrait4x5: return "Instagram portrait post"
        case .portrait3x4: return "Tall photo shape"
        case .landscape4x3: return "Classic television and tablets"
        case .cinematic21x9: return "Wide cinema look"
        }
    }

    /// Frame size whose shorter side is `shortSide` pixels (for example 1080
    /// gives 1920x1080 for 16:9 and 1080x1920 for 9:16). Both sides are even,
    /// which video encoders require.
    func renderSize(shortSide: Int) -> PixelSize {
        let short = max(2, shortSide - shortSide % 2)
        let big = max(ratio.width, ratio.height)
        let small = min(ratio.width, ratio.height)
        var long = Int((Double(short) * Double(big) / Double(small)).rounded())
        if long % 2 != 0 { long += 1 }
        return ratio.width >= ratio.height
            ? PixelSize(width: long, height: short)
            : PixelSize(width: short, height: long)
    }
}

enum MediaKind: String, Codable, Sendable {
    case video
    case audio
    case image
}

/// A source file copied into the project's Media folder.
struct MediaItem: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    /// File name inside the project's Media folder.
    var fileName: String
    /// Name the file had when it was imported, for display.
    var originalName: String
    /// Zero for images.
    var duration: MediaTime
    /// Display size after the recorded orientation is applied. Zero for audio.
    var pixelWidth: Int
    var pixelHeight: Int
    var hasAudio: Bool
    var kind: MediaKind

    init(
        id: UUID,
        fileName: String,
        originalName: String,
        duration: MediaTime,
        pixelWidth: Int,
        pixelHeight: Int,
        hasAudio: Bool,
        kind: MediaKind = .video
    ) {
        self.id = id
        self.fileName = fileName
        self.originalName = originalName
        self.duration = duration
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.hasAudio = hasAudio
        self.kind = kind
    }

    enum CodingKeys: String, CodingKey {
        case id, fileName, originalName, duration, pixelWidth, pixelHeight, hasAudio, kind
    }

    /// A plain file name: no folders, no "..", not hidden. The name is
    /// joined to the project's Media folder to read and to delete the file,
    /// so anything else could reach outside the project.
    static func isSafeFileName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 255, !name.hasPrefix(".") else { return false }
        guard !name.contains("/"), !name.contains("\\"), !name.contains("\0") else { return false }
        return name == (name as NSString).lastPathComponent
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        fileName = try container.decode(String.self, forKey: .fileName)
        guard MediaItem.isSafeFileName(fileName) else {
            throw DecodingError.dataCorruptedError(
                forKey: .fileName, in: container,
                debugDescription: "A media file name must be a plain name inside the project's Media folder."
            )
        }
        originalName = try container.decode(String.self, forKey: .originalName)
        duration = try container.decode(MediaTime.self, forKey: .duration)
        pixelWidth = try container.decode(Int.self, forKey: .pixelWidth)
        pixelHeight = try container.decode(Int.self, forKey: .pixelHeight)
        hasAudio = try container.decode(Bool.self, forKey: .hasAudio)
        // Format 1 had only video.
        kind = try container.decodeIfPresent(MediaKind.self, forKey: .kind) ?? .video
    }
}

/// A trimmed piece of a video placed on the main track. Non-destructive: it
/// only stores which part of the source to show and how.
struct Clip: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var mediaID: UUID
    /// Where in the source this clip begins.
    var sourceStart: MediaTime
    /// How long the clip plays on the timeline, after its speed is applied.
    var duration: MediaTime
    /// 0 is silent, 1 is the original level, 2 is double.
    var volume: Double = 1
    var isMuted: Bool = false
    /// 1 is normal, 0.5 is half speed (slow motion), 2 is double speed.
    var speed: Double = 1
    var framing = ClipFraming()
    var look = ClipLook()
    /// How this clip takes over from the one before it. Ignored on the
    /// first clip.
    var transitionIn: ClipTransition?
    /// Pan & Zoom: the End position and how the picture gets there from
    /// the clip's framing, which is the Start position. Nil keeps the
    /// framing throughout.
    var motion: ClipMotion?
    /// Makes one colour of the picture see-through (green screen), so
    /// pictures placed behind the video show through.
    var chromaKey: ChromaKey?
    /// A change of speed across the clip. When set, `speed` holds the
    /// average it gives.
    var speedRamp: SpeedRamp?
    /// A still: the clip holds the one frame at `sourceStart` for its whole
    /// length, without sound.
    var isFreezeFrame: Bool = false
    /// Set while the clip plays backwards: what it showed before.
    var reversedFrom: ReverseOrigin?

    static let speedRange: ClosedRange<Double> = 0.25...4

    enum CodingKeys: String, CodingKey {
        case id, mediaID, sourceStart, duration, volume, isMuted, speed, framing, look, transitionIn
        case motion, chromaKey
        case speedRamp, isFreezeFrame, reversedFrom
    }

    /// How much of the source the clip uses. A still uses a single frame.
    var sourceDuration: MediaTime { isFreezeFrame ? .zero : duration.scaled(by: speed) }
    var sourceEnd: MediaTime { sourceStart + sourceDuration }
}

extension Clip {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        mediaID = try container.decode(UUID.self, forKey: .mediaID)
        sourceStart = try container.decode(MediaTime.self, forKey: .sourceStart)
        duration = try container.decode(MediaTime.self, forKey: .duration)
        volume = try container.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        // Added in format 3.
        speed = try container.decodeIfPresent(Double.self, forKey: .speed) ?? 1
        framing = try container.decodeIfPresent(ClipFraming.self, forKey: .framing) ?? ClipFraming()
        look = try container.decodeIfPresent(ClipLook.self, forKey: .look) ?? ClipLook()
        transitionIn = try container.decodeIfPresent(ClipTransition.self, forKey: .transitionIn)
        // Added in format 4.
        motion = try container.decodeIfPresent(ClipMotion.self, forKey: .motion)
        chromaKey = try container.decodeIfPresent(ChromaKey.self, forKey: .chromaKey)
        // Added in format 5.
        speedRamp = try container.decodeIfPresent(SpeedRamp.self, forKey: .speedRamp)
        isFreezeFrame = try container.decodeIfPresent(Bool.self, forKey: .isFreezeFrame) ?? false
        reversedFrom = try container.decodeIfPresent(ReverseOrigin.self, forKey: .reversedFrom)
    }
}

enum TrackKind: String, Codable, Sendable {
    case video
}

/// The main row of clips. Clips sit back to back with no gaps, so a clip's
/// start time is the sum of the durations before it.
struct Track: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var kind: TrackKind = .video
    var clips: [Clip] = []
}

/// Something placed freely in time above or below the main track.
protocol TimedItem: Identifiable where ID == UUID {
    var id: UUID { get set }
    var start: MediaTime { get set }
    var duration: MediaTime { get set }
    /// Which row it is drawn on. Higher overlay rows are drawn on top.
    var lane: Int { get set }
}

extension TimedItem {
    var end: MediaTime { start + duration }

    func overlaps(start otherStart: MediaTime, duration otherDuration: MediaTime) -> Bool {
        start < otherStart + otherDuration && otherStart < end
    }
}

struct RGBAColor: Codable, Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    static let white = RGBAColor(red: 1, green: 1, blue: 1)
    static let black = RGBAColor(red: 0, green: 0, blue: 0)

    /// Swatches offered in the text editor.
    static let palette: [RGBAColor] = [
        .white,
        .black,
        RGBAColor(red: 0.98, green: 0.62, blue: 0.16),
        RGBAColor(red: 1.00, green: 0.84, blue: 0.20),
        RGBAColor(red: 0.93, green: 0.26, blue: 0.27),
        RGBAColor(red: 0.91, green: 0.30, blue: 0.60),
        RGBAColor(red: 0.26, green: 0.60, blue: 0.96),
        RGBAColor(red: 0.20, green: 0.78, blue: 0.48),
    ]
}

/// The kinds of lettering a title can use. All are Apple's system faces, so
/// nothing has to be licensed or shipped. Marathi and Hindi are drawn with
/// the system's Devanagari face whichever is chosen.
enum TextFace: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard
    case rounded
    case serif
    case mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return "Standard"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .mono: return "Typewriter"
        }
    }
}

enum TextAlignmentChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case leading
    case center
    case trailing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leading: return "Left"
        case .center: return "Centre"
        case .trailing: return "Right"
        }
    }

    var symbol: String {
        switch self {
        case .leading: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .trailing: return "text.alignright"
        }
    }
}

struct TextStyle: Codable, Equatable, Sendable {
    var text: String
    var color: RGBAColor = .white
    var isBold: Bool = true
    /// A dark rounded box behind the text.
    var hasBackground: Bool = false
    var hasShadow: Bool = true
    var face: TextFace = .standard
    /// Slanted. Done by leaning the letters, so it works in every script.
    var isItalic: Bool = false
    /// Only seen when the text runs to more than one line.
    var alignment: TextAlignmentChoice = .center
    /// A line round each letter, 0 (none) to 1 (heavy). Dark round light
    /// letters and light round dark ones.
    var outline: Double = 0
    /// Extra room between letters, as a share of the letter size.
    var letterSpacing: Double = 0
    /// Extra room between lines, as a share of the letter size.
    var lineSpacing: Double = 0

    static let outlineRange = 0.0...1.0
    static let letterSpacingRange = -0.05...0.4
    static let lineSpacingRange = 0.0...1.0

    /// Light letters get a dark outline and dark letters a light one.
    var outlineIsLight: Bool {
        0.299 * color.red + 0.587 * color.green + 0.114 * color.blue < 0.4
    }
}

extension TextStyle {
    /// Projects saved before these settings existed open with the defaults.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        text = try values.decode(String.self, forKey: .text)
        color = try values.decodeIfPresent(RGBAColor.self, forKey: .color) ?? .white
        isBold = try values.decodeIfPresent(Bool.self, forKey: .isBold) ?? true
        hasBackground = try values.decodeIfPresent(Bool.self, forKey: .hasBackground) ?? false
        hasShadow = try values.decodeIfPresent(Bool.self, forKey: .hasShadow) ?? true
        // A face or alignment this version does not know falls back.
        face = (try? values.decodeIfPresent(TextFace.self, forKey: .face)) ?? .standard
        isItalic = try values.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        alignment = (try? values.decodeIfPresent(TextAlignmentChoice.self, forKey: .alignment)) ?? .center
        let number: (CodingKeys, ClosedRange<Double>) throws -> Double = { key, range in
            let value = try values.decodeIfPresent(Double.self, forKey: key) ?? 0
            return value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : 0
        }
        outline = try number(.outline, Self.outlineRange)
        letterSpacing = try number(.letterSpacing, Self.letterSpacingRange)
        lineSpacing = try number(.lineSpacing, Self.lineSpacingRange)
    }
}

enum OverlayContent: Codable, Equatable, Sendable {
    case text(TextStyle)
    case image(mediaID: UUID)
    /// A second video playing on top of (or behind) the main one.
    case video(mediaID: UUID)
}

/// A title, a picture or a second video shown on top of the main video for
/// part of the timeline.
struct Overlay: Codable, Equatable, TimedItem, Sendable {
    var id: UUID = UUID()
    var content: OverlayContent
    var start: MediaTime
    var duration: MediaTime
    var lane: Int = 0
    /// Centre of the overlay as a fraction of the canvas, measured from the
    /// top-left corner. (0.5, 0.5) is the middle.
    var centerX: Double = 0.5
    var centerY: Double = 0.5
    /// Text: letter height as a fraction of the canvas height.
    /// Image: width as a fraction of the canvas width.
    var size: Double
    /// Clockwise.
    var rotationDegrees: Double = 0
    var opacity: Double = 1
    /// Animation: fixed points the overlay glides between. Empty means it
    /// stays as the values above say. Kept in time order.
    var keyframes: [OverlayKeyframe] = []
    /// Drawn under the video instead of on top. It shows where the video
    /// leaves the canvas empty, or through a green screen.
    var isBehindVideo: Bool = false
    /// Pictures and videos: makes one colour see-through.
    var chromaKey: ChromaKey?
    /// Videos only: where in the source file it begins.
    var sourceStart: MediaTime = .zero
    /// Videos only: 0 is silent, 1 is the original level, 2 is double.
    var volume: Double = 1
    var isMuted: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, content, start, duration, lane, centerX, centerY, size, rotationDegrees, opacity
        case keyframes, isBehindVideo, chromaKey
        case sourceStart, volume, isMuted
    }

    static let defaultTextSize = 0.07
    static let defaultImageSize = 0.4
    static let defaultVideoSize = 0.45
    static let textSizeRange: ClosedRange<Double> = 0.02...0.3
    static let imageSizeRange: ClosedRange<Double> = 0.05...2

    var isText: Bool {
        if case .text = content { return true }
        return false
    }

    var sizeRange: ClosedRange<Double> {
        isText ? Self.textSizeRange : Self.imageSizeRange
    }

    var imageMediaID: UUID? {
        if case .image(let mediaID) = content { return mediaID }
        return nil
    }

    var videoMediaID: UUID? {
        if case .video(let mediaID) = content { return mediaID }
        return nil
    }

    var isVideo: Bool { videoMediaID != nil }

    /// The file a picture or video overlay shows.
    var mediaID: UUID? { imageMediaID ?? videoMediaID }

    /// A short name for what kind of thing this is.
    var kindName: String {
        switch content {
        case .text: return "Text"
        case .image: return "Photo"
        case .video: return "Video on top"
        }
    }

    var kindSymbol: String {
        switch content {
        case .text: return "textformat"
        case .image: return "photo"
        case .video: return "pip"
        }
    }
}

extension Overlay {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        content = try container.decode(OverlayContent.self, forKey: .content)
        start = try container.decode(MediaTime.self, forKey: .start)
        duration = try container.decode(MediaTime.self, forKey: .duration)
        lane = try container.decodeIfPresent(Int.self, forKey: .lane) ?? 0
        centerX = try container.decodeIfPresent(Double.self, forKey: .centerX) ?? 0.5
        centerY = try container.decodeIfPresent(Double.self, forKey: .centerY) ?? 0.5
        size = try container.decode(Double.self, forKey: .size)
        rotationDegrees = try container.decodeIfPresent(Double.self, forKey: .rotationDegrees) ?? 0
        opacity = try container.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        // Added in format 4.
        keyframes = try container.decodeIfPresent([OverlayKeyframe].self, forKey: .keyframes) ?? []
        isBehindVideo = try container.decodeIfPresent(Bool.self, forKey: .isBehindVideo) ?? false
        chromaKey = try container.decodeIfPresent(ChromaKey.self, forKey: .chromaKey)
        // Added in format 5.
        sourceStart = try container.decodeIfPresent(MediaTime.self, forKey: .sourceStart) ?? .zero
        volume = try container.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
    }
}

/// Music or other sound placed under the video.
struct AudioClip: Codable, Equatable, TimedItem, Sendable {
    var id: UUID = UUID()
    var mediaID: UUID
    /// Where on the timeline it begins.
    var start: MediaTime
    /// Where in the source file it begins.
    var sourceStart: MediaTime
    var duration: MediaTime
    var lane: Int = 0
    var volume: Double = 1
    var isMuted: Bool = false
    var fadeIn: MediaTime = .zero
    var fadeOut: MediaTime = .zero
    /// Voice-overs are marked as voice, so music can make room for them.
    var role: AudioRole = .music
    /// Music only: dips while a voice clip is playing.
    var ducksUnderVoice: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, mediaID, start, sourceStart, duration, lane, volume, isMuted, fadeIn, fadeOut
        case role, ducksUnderVoice
    }
}

extension AudioClip {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        mediaID = try container.decode(UUID.self, forKey: .mediaID)
        start = try container.decode(MediaTime.self, forKey: .start)
        sourceStart = try container.decode(MediaTime.self, forKey: .sourceStart)
        duration = try container.decode(MediaTime.self, forKey: .duration)
        lane = try container.decodeIfPresent(Int.self, forKey: .lane) ?? 0
        volume = try container.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        fadeIn = try container.decodeIfPresent(MediaTime.self, forKey: .fadeIn) ?? .zero
        fadeOut = try container.decodeIfPresent(MediaTime.self, forKey: .fadeOut) ?? .zero
        // Added in format 4.
        role = try container.decodeIfPresent(AudioRole.self, forKey: .role) ?? .music
        ducksUnderVoice = try container.decodeIfPresent(Bool.self, forKey: .ducksUnderVoice) ?? false
    }
}

struct Timeline: Codable, Equatable, Sendable {
    var tracks: [Track] = [Track()]
    var overlays: [Overlay] = []
    var audioClips: [AudioClip] = []
    /// Rows that are locked, muted or hidden, by `TimelineRow.key`. A row
    /// with nothing switched on has no entry.
    var rowStates: [String: RowState] = [:]

    init() {}

    enum CodingKeys: String, CodingKey {
        case tracks, overlays, audioClips, rowStates
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tracks = try container.decodeIfPresent([Track].self, forKey: .tracks) ?? [Track()]
        // Added in format 2.
        overlays = try container.decodeIfPresent([Overlay].self, forKey: .overlays) ?? []
        audioClips = try container.decodeIfPresent([AudioClip].self, forKey: .audioClips) ?? []
        // Added in format 6.
        rowStates = try container.decodeIfPresent([String: RowState].self, forKey: .rowStates) ?? [:]
    }

    /// Clips of the main video track.
    var clips: [Clip] {
        get { tracks.first?.clips ?? [] }
        set {
            if tracks.isEmpty { tracks = [Track()] }
            tracks[0].clips = newValue
        }
    }

    /// How long the clip at `index` plays together with the clip before it:
    /// the length of its transition, never more than half of either clip, so
    /// two transitions cannot run into each other.
    func overlap(beforeClipAt index: Int) -> MediaTime {
        let clips = self.clips
        guard index > 0, index < clips.count, let transition = clips[index].transitionIn else { return .zero }
        let halfPrevious = MediaTime(ticks: clips[index - 1].duration.ticks / 2)
        let halfCurrent = MediaTime(ticks: clips[index].duration.ticks / 2)
        return max(.zero, min(transition.duration, min(halfPrevious, halfCurrent)))
    }

    /// The length of the project. The main video track decides it; overlays
    /// and audio never extend it. Transitions shorten it, because two clips
    /// play at once while one lasts.
    var duration: MediaTime {
        let clips = self.clips
        var total = MediaTime.zero
        for index in clips.indices {
            total += clips[index].duration - overlap(beforeClipAt: index)
        }
        return total
    }

    func startTime(ofClipAt index: Int) -> MediaTime {
        let clips = self.clips
        var start = MediaTime.zero
        for current in clips.indices {
            start -= overlap(beforeClipAt: current)
            if current >= index { break }
            start += clips[current].duration
        }
        return start
    }

    func index(ofClip id: UUID) -> Int? {
        clips.firstIndex { $0.id == id }
    }

    /// Index of the clip playing at `time` (start inclusive, end exclusive).
    /// During a transition this is the incoming clip.
    func clipIndex(containing time: MediaTime) -> Int? {
        let clips = self.clips
        var found: Int?
        var start = MediaTime.zero
        for (index, clip) in clips.enumerated() {
            start -= overlap(beforeClipAt: index)
            let end = start + clip.duration
            if time >= start && time < end { found = index }
            start = end
        }
        return found
    }

    var overlayLaneCount: Int {
        (overlays.map(\.lane).max() ?? -1) + 1
    }

    var audioLaneCount: Int {
        (audioClips.map(\.lane).max() ?? -1) + 1
    }
}

struct Project: Codable, Equatable, Identifiable, Sendable {
    /// Bump when the saved format changes, and add a step to `ProjectMigrator`.
    /// 1: one video track. 2: adds overlays, audio clips and media kinds.
    /// 3: adds clip speed, framing, looks, transitions, presets and guides.
    /// 4: adds keyframes, clip motion, green screen and audio roles.
    /// 5: adds speed ramps, still frames, reversed clips and videos on top.
    /// 6: adds locked, muted and hidden rows.
    /// 7: adds easing, timing and extra positions to clip motion (Pan & Zoom).
    static let currentFormatVersion = 7

    var formatVersion: Int = Project.currentFormatVersion
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var canvas: CanvasPreset
    var frameRate: Int
    var media: [MediaItem] = []
    var timeline: Timeline = Timeline()
    /// The creator preset the project was started from, if any.
    var presetID: String?
    /// Guide lines drawn over the preview. Never exported.
    var guide: SafeGuide?

    var preset: CreatorPreset? { CreatorPreset.find(presetID) }

    func mediaItem(for clip: Clip) -> MediaItem? {
        mediaItem(id: clip.mediaID)
    }

    func mediaItem(id: UUID) -> MediaItem? {
        media.first { $0.id == id }
    }
}
