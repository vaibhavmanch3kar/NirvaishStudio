import Foundation

/// One row of the timeline: a row of titles, photos and videos on top, the
/// main row of clips, or a row of sound.
enum TimelineRow: Hashable, Sendable {
    case overlay(Int)
    case main
    case audio(Int)

    /// The name the row's state is saved under.
    var key: String {
        switch self {
        case .overlay(let lane): return "overlay-\(lane)"
        case .main: return "main"
        case .audio(let lane): return "audio-\(lane)"
        }
    }

    var title: String {
        switch self {
        case .overlay(let lane): return "Layer row \(lane + 1)"
        case .main: return "Main video row"
        case .audio(let lane): return "Sound row \(lane + 1)"
        }
    }
}

/// What the user has switched on for a row.
struct RowState: Codable, Equatable, Sendable {
    /// Nothing on the row can be changed.
    var isLocked = false
    /// The row's sound is left out of the preview and the export.
    var isMuted = false
    /// The row's pictures and sound are left out of the preview and the export.
    var isHidden = false

    var isDefault: Bool { !isLocked && !isMuted && !isHidden }

    enum CodingKeys: String, CodingKey {
        case isLocked, isMuted, isHidden
    }

    init(isLocked: Bool = false, isMuted: Bool = false, isHidden: Bool = false) {
        self.isLocked = isLocked
        self.isMuted = isMuted
        self.isHidden = isHidden
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        isMuted = try container.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        isHidden = try container.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
    }
}

extension Timeline {
    func state(of row: TimelineRow) -> RowState {
        rowStates[row.key] ?? RowState()
    }

    /// Rows with nothing switched on are not stored.
    mutating func setState(_ state: RowState, of row: TimelineRow) {
        rowStates[row.key] = state.isDefault ? nil : state
    }

    /// Every row that exists, top to bottom as the timeline draws them.
    var rows: [TimelineRow] {
        var result: [TimelineRow] = (0..<overlayLaneCount).reversed().map { TimelineRow.overlay($0) }
        result.append(TimelineRow.main)
        result.append(contentsOf: (0..<audioLaneCount).map { TimelineRow.audio($0) })
        return result
    }

    /// Whether anything on the row makes sound, so a mute switch means something.
    func rowHasSound(_ row: TimelineRow) -> Bool {
        switch row {
        case .overlay(let lane): return overlays.contains { $0.lane == lane && $0.isVideo }
        case .main: return !clips.isEmpty
        case .audio: return true
        }
    }

    /// Hiding is for the rows drawn over the video. The main row is the video.
    func rowCanBeHidden(_ row: TimelineRow) -> Bool {
        if case .overlay = row { return true }
        return false
    }

    var lockedOverlayLanes: Set<Int> {
        Set((0..<overlayLaneCount).filter { state(of: .overlay($0)).isLocked })
    }

    var lockedAudioLanes: Set<Int> {
        Set((0..<audioLaneCount).filter { state(of: .audio($0)).isLocked })
    }

    func row(ofOverlay id: UUID) -> TimelineRow? {
        overlays.first(where: { $0.id == id }).map { TimelineRow.overlay($0.lane) }
    }

    func row(ofAudio id: UUID) -> TimelineRow? {
        audioClips.first(where: { $0.id == id }).map { TimelineRow.audio($0.lane) }
    }

    /// Forgets the state of rows that no longer hold anything, so a row that
    /// appears there later starts fresh.
    mutating func pruneRowStates() {
        guard !rowStates.isEmpty else { return }
        let live = Set(rows.map(\.key))
        rowStates = rowStates.filter { live.contains($0.key) }
    }

    /// The timeline as it is played and exported: hidden rows are left out
    /// and muted rows are silent. Clips of the main row are never removed,
    /// so the length does not change.
    func rendered() -> Timeline {
        guard !rowStates.isEmpty else { return self }
        var result = self
        result.overlays = overlays.compactMap { overlay in
            let state = state(of: .overlay(overlay.lane))
            if state.isHidden { return nil }
            var overlay = overlay
            if state.isMuted { overlay.isMuted = true }
            return overlay
        }
        if state(of: .main).isMuted {
            result.clips = clips.map { clip in
                var clip = clip
                clip.isMuted = true
                return clip
            }
        }
        result.audioClips = audioClips.map { audio in
            var audio = audio
            if state(of: .audio(audio.lane)).isMuted { audio.isMuted = true }
            return audio
        }
        return result
    }

    /// True when going from `self` to `other` would change anything on a
    /// row that is locked in `self`: its items, their order or their timing,
    /// or another item arriving on it.
    func lockedRowsDiffer(from other: Timeline) -> Bool {
        if state(of: .main).isLocked, clips != other.clips { return true }
        for lane in lockedOverlayLanes
        where overlays.filter({ $0.lane == lane }) != other.overlays.filter({ $0.lane == lane }) {
            return true
        }
        for lane in lockedAudioLanes
        where audioClips.filter({ $0.lane == lane }) != other.audioClips.filter({ $0.lane == lane }) {
            return true
        }
        return false
    }

    /// A short sentence about rows left out of the video, or nil.
    var leftOutSummary: String? {
        let hidden = rows.filter { state(of: $0).isHidden }.count
        let muted = rows.filter { !state(of: $0).isHidden && state(of: $0).isMuted && rowHasSound($0) }.count
        var parts: [String] = []
        if hidden > 0 { parts.append(hidden == 1 ? "1 row is hidden" : "\(hidden) rows are hidden") }
        if muted > 0 { parts.append(muted == 1 ? "1 row is muted" : "\(muted) rows are muted") }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " and ") + ". The export leaves them out, as the preview does."
    }
}

extension TimelineEditor {
    /// The row a new or moved item goes on: the lowest one where it overlaps
    /// nothing, skipping locked rows. With `staying`, an item on a row that
    /// has something switched on keeps that row while it still fits there,
    /// so moving a hidden or muted item does not quietly bring it back.
    static func lane<Item: TimedItem>(
        for item: Item, among items: [Item], staying: Bool = false,
        row: (Int) -> TimelineRow, in timeline: Timeline
    ) -> Int {
        let rowCount = (items.map(\.lane).max() ?? -1) + 1
        let locked = Set((0..<rowCount).filter { timeline.state(of: row($0)).isLocked })
        if staying, !locked.contains(item.lane), !timeline.state(of: row(item.lane)).isDefault {
            let blocked = items.contains {
                $0.id != item.id && $0.lane == item.lane && $0.overlaps(start: item.start, duration: item.duration)
            }
            if !blocked { return item.lane }
        }
        return freeLane(
            start: item.start, duration: item.duration, among: items, ignoring: item.id, avoiding: locked
        )
    }

    /// Switches one thing on or off for a row.
    static func setRowState(_ state: RowState, of row: TimelineRow, in timeline: inout Timeline) {
        var state = state
        if !timeline.rowCanBeHidden(row) { state.isHidden = false }
        timeline.setState(state, of: row)
    }
}
