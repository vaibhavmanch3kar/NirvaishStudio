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

    var id: String { rawValue }

    /// Width and height of the aspect ratio.
    var ratio: (width: Int, height: Int) {
        switch self {
        case .landscape16x9: return (16, 9)
        case .portrait9x16: return (9, 16)
        case .square1x1: return (1, 1)
        case .portrait4x5: return (4, 5)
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
        }
    }

    var subtitle: String {
        switch self {
        case .landscape16x9: return "YouTube video"
        case .portrait9x16: return "Reels, Shorts, WhatsApp Status"
        case .square1x1: return "Instagram square post"
        case .portrait4x5: return "Instagram portrait post"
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

/// A source file copied into the project's Media folder.
struct MediaItem: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    /// File name inside the project's Media folder.
    var fileName: String
    /// Name the file had when it was imported, for display.
    var originalName: String
    var duration: MediaTime
    /// Display size after the recorded orientation is applied.
    var pixelWidth: Int
    var pixelHeight: Int
    var hasAudio: Bool
}

/// A trimmed piece of a media item placed on a track. Non-destructive: it only
/// stores which part of the source to show.
struct Clip: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var mediaID: UUID
    /// Where in the source this clip begins.
    var sourceStart: MediaTime
    /// How long the clip plays.
    var duration: MediaTime
    /// 0 is silent, 1 is the original level, 2 is double.
    var volume: Double = 1
    var isMuted: Bool = false

    var sourceEnd: MediaTime { sourceStart + duration }
}

enum TrackKind: String, Codable, Sendable {
    case video
}

/// A row of clips. On the primary video track clips sit back to back with no
/// gaps, so a clip's start time is the sum of the durations before it.
struct Track: Codable, Equatable, Identifiable, Sendable {
    var id: UUID = UUID()
    var kind: TrackKind = .video
    var clips: [Clip] = []
}

struct Timeline: Codable, Equatable, Sendable {
    var tracks: [Track] = [Track()]

    /// Clips of the primary video track.
    var clips: [Clip] {
        get { tracks.first?.clips ?? [] }
        set {
            if tracks.isEmpty { tracks = [Track()] }
            tracks[0].clips = newValue
        }
    }

    var duration: MediaTime {
        clips.reduce(MediaTime.zero) { $0 + $1.duration }
    }

    func startTime(ofClipAt index: Int) -> MediaTime {
        clips.prefix(max(index, 0)).reduce(MediaTime.zero) { $0 + $1.duration }
    }

    func index(ofClip id: UUID) -> Int? {
        clips.firstIndex { $0.id == id }
    }

    /// Index of the clip playing at `time` (start inclusive, end exclusive).
    func clipIndex(containing time: MediaTime) -> Int? {
        var start = MediaTime.zero
        for (index, clip) in clips.enumerated() {
            let end = start + clip.duration
            if time >= start && time < end { return index }
            start = end
        }
        return nil
    }
}

struct Project: Codable, Equatable, Identifiable, Sendable {
    /// Bump when the saved format changes, and add a step to `ProjectMigrator`.
    static let currentFormatVersion = 1

    var formatVersion: Int = Project.currentFormatVersion
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var canvas: CanvasPreset
    var frameRate: Int
    var media: [MediaItem] = []
    var timeline: Timeline = Timeline()

    func mediaItem(for clip: Clip) -> MediaItem? {
        media.first { $0.id == clip.mediaID }
    }
}
