import Foundation

// Edit Doctor: the rules that look over a project before it is exported.
// Everything here is plain arithmetic on the project and on numbers measured
// from its files, so the same rules run in the app and in the tests. Nothing
// is changed by looking; a fix is a separate, undoable edit the user asks for.

/// The item on the timeline a finding is about.
enum DoctorTarget: Equatable, Sendable {
    case clip(UUID)
    case overlay(UUID)
    case audio(UUID)
}

/// A change Edit Doctor can make when asked. Each is one ordinary edit, so
/// Undo takes it back.
enum DoctorFix: Equatable, Sendable {
    /// Moves a title so that its middle is inside the safe area.
    case moveIntoSafeArea(overlayID: UUID)
    /// Makes the pictures cover the frame instead of leaving bars.
    case fillFrame(clipIDs: [UUID])
    /// Raises the exposure of a dark clip.
    case brighten(clipID: UUID)

    var title: String {
        switch self {
        case .moveIntoSafeArea: return "Move it inside"
        case .fillFrame: return "Fill the frame"
        case .brighten: return "Brighten"
        }
    }
}

struct DoctorFinding: Identifiable, Equatable, Sendable {
    enum Severity: Int, Comparable, Sendable {
        /// Worth knowing; often intended.
        case note = 0
        /// Likely to look or sound wrong.
        case warning = 1
        /// The export will fail or lose something.
        case problem = 2

        static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }

        var title: String {
            switch self {
            case .note: return "Worth a look"
            case .warning: return "Likely to show"
            case .problem: return "Fix before exporting"
            }
        }
    }

    enum Kind: String, Sendable {
        case nothingToExport
        case missingMedia
        case lowStorage
        case textOutsideSafeArea
        case blackClip
        case darkClip
        case softClip
        case bars
        case noSound
        case silentClip
        case longSilence
        case distortedSound
        case unevenVolume
    }

    var kind: Kind
    var severity: Severity
    var title: String
    var detail: String
    var target: DoctorTarget?
    var fix: DoctorFix?
    /// Stable for one item and one kind of finding, so the list can be
    /// redrawn after a fix without jumping.
    var id: String
}

/// Numbers measured from one stretch of sound.
struct SoundMeasure: Equatable, Sendable {
    /// Loudness (0 to 1) of consecutive windows.
    var levels: [Float]
    var windowSeconds: Double
    /// The share of samples at full scale, where sound is cut off.
    var clippedShare: Double

    init(levels: [Float], windowSeconds: Double = 0.05, clippedShare: Double = 0) {
        self.levels = levels
        self.windowSeconds = windowSeconds
        self.clippedShare = clippedShare
    }
}

/// Numbers measured from one frame of a clip.
struct FrameMeasure: Equatable, Sendable {
    /// Average brightness, 0 (black) to 1 (white).
    var brightness: Double
    /// How much the brightness varies across the frame.
    var spread: Double
    /// Strength of the crispest edges: the brightness step between
    /// neighbouring points that only the strongest 1 in 100 exceed.
    var detail: Double
}

struct ClipMeasure: Equatable, Sendable {
    var frames: [FrameMeasure] = []
    /// Nil when the clip has no sound or it was not measured.
    var sound: SoundMeasure?
}

/// Everything Edit Doctor learned by reading the files.
struct DoctorFacts: Equatable, Sendable {
    /// Files the project refers to that are not in its folder.
    var missingMediaIDs: Set<UUID> = []
    /// By clip id. A clip that was not measured has no entry.
    var clips: [UUID: ClipMeasure] = [:]
    /// Bytes the export wants free, and bytes free now. Nil when unknown.
    var storageNeeded: Int64?
    var storageAvailable: Int64?
    /// Clips left unmeasured because the project has more than the limit.
    var unmeasuredClips = 0
}

enum ProjectDoctor {
    // The limits below are working values chosen from the arithmetic of the
    // measures, not figures published by anyone. Brightness, silence and
    // cut-off sound are well defined; "soft" is a judgement and is only
    // ever reported as worth a look.

    /// Every sampled frame below this is black.
    static let blackBrightness = 0.04
    /// The average of the sampled frames below this is dark.
    static let darkBrightness = 0.16
    /// A frame with this much variation has something in it to be sharp.
    static let softMinimumSpread = 0.08
    /// Crispest edge divided by variation; below this the frame has shapes
    /// but not one crisp edge. Tried on 98 stretches of real video on
    /// 24 December 2026 (docs/KNOWN_ISSUES.md): none flagged as they were,
    /// most flagged once heavily blurred. Mild softness passes unnoticed.
    static let softDetailRatio = 0.25
    /// Loudness below this is silence.
    static let silenceLevel: Float = 0.003
    /// Loudness above this counts as someone or something being heard.
    static let heardLevel: Float = 0.01
    /// A silent stretch this long inside a clip is reported.
    static let longSilenceSeconds = 3.0
    /// More than this share of samples at full scale is distortion.
    static let clippedShare = 0.001
    /// One clip this many times louder than another is uneven.
    static let unevenRatio = 4.0
    /// Exposure added by the Brighten fix, in stops.
    static let brightenStops = 0.8
    /// A picture this much wider or taller than the frame leaves bars.
    static let barsTolerance = 0.03

    /// The margins titles should stay inside: the project's own guide, or a
    /// plain title-safe margin when it has none.
    static func safeGuide(for project: Project) -> SafeGuide {
        let guide = project.guide ?? .titleSafe
        return guide == .none ? .titleSafe : guide
    }

    static func examine(_ project: Project, facts: DoctorFacts) -> [DoctorFinding] {
        var findings: [DoctorFinding] = []
        let timeline = project.timeline
        let clips = timeline.clips

        guard !clips.isEmpty else {
            return [DoctorFinding(
                kind: .nothingToExport, severity: .problem,
                title: "There is no video yet",
                detail: "Add at least one video or photo to the main row before exporting.",
                target: nil, fix: nil, id: "nothingToExport"
            )]
        }

        findings += missingMedia(project, facts: facts)
        findings += storage(facts)
        findings += titles(project)
        findings += bars(project)
        findings += pictures(project, facts: facts)
        findings += sound(project, facts: facts)

        // Most serious first; within a level the order they were found in,
        // which follows the timeline.
        return findings.enumerated().sorted { a, b in
            a.element.severity != b.element.severity
                ? a.element.severity > b.element.severity
                : a.offset < b.offset
        }.map(\.element)
    }

    // MARK: Files and storage

    private static func missingMedia(_ project: Project, facts: DoctorFacts) -> [DoctorFinding] {
        let timeline = project.timeline
        var result: [DoctorFinding] = []
        var seen = Set<UUID>()
        func report(_ mediaID: UUID, target: DoctorTarget, what: String) {
            let known = project.mediaItem(id: mediaID)
            guard known == nil || facts.missingMediaIDs.contains(mediaID) else { return }
            guard seen.insert(mediaID).inserted else { return }
            let name = known?.originalName ?? "A file"
            result.append(DoctorFinding(
                kind: .missingMedia, severity: .problem,
                title: "\(name) is missing",
                detail: "The file behind this \(what) is no longer in the project, so the export would stop. Delete the \(what) or add the file again.",
                target: target, fix: nil, id: "missingMedia-\(mediaID.uuidString)"
            ))
        }
        for clip in timeline.clips {
            report(clip.mediaID, target: .clip(clip.id), what: "clip")
        }
        for overlay in timeline.overlays {
            if let mediaID = overlay.mediaID {
                report(mediaID, target: .overlay(overlay.id), what: overlay.isVideo ? "video on top" : "photo")
            }
        }
        for audio in timeline.audioClips {
            report(audio.mediaID, target: .audio(audio.id), what: "sound")
        }
        return result
    }

    private static func storage(_ facts: DoctorFacts) -> [DoctorFinding] {
        guard let needed = facts.storageNeeded, let available = facts.storageAvailable, available < needed else {
            return []
        }
        let megabyte: Int64 = 1_048_576
        return [DoctorFinding(
            kind: .lowStorage, severity: .problem,
            title: "Not enough free storage",
            detail: "About \(needed / megabyte) MB should be free to export and \(available / megabyte) MB is. Free some space on the iPhone first.",
            target: nil, fix: nil, id: "lowStorage"
        )]
    }

    // MARK: Titles

    /// Whether a point (fractions of the canvas) is inside the guide.
    static func isInside(_ guide: SafeGuide, x: Double, y: Double) -> Bool {
        let insets = guide.insets
        let tolerance = 0.0005
        return x >= insets.left - tolerance && x <= 1 - insets.right + tolerance
            && y >= insets.top - tolerance && y <= 1 - insets.bottom + tolerance
    }

    /// The nearest point inside the guide.
    static func moved(into guide: SafeGuide, x: Double, y: Double) -> (x: Double, y: Double) {
        let insets = guide.insets
        return (
            min(max(x, insets.left), 1 - insets.right),
            min(max(y, insets.top), 1 - insets.bottom)
        )
    }

    private static func titles(_ project: Project) -> [DoctorFinding] {
        let guide = safeGuide(for: project)
        var result: [DoctorFinding] = []
        for overlay in project.timeline.overlays {
            guard case .text(let style) = overlay.content else { continue }
            var points = [(overlay.centerX, overlay.centerY)]
            points += overlay.keyframes.map { ($0.state.centerX, $0.state.centerY) }
            // An animated title uses only its keyframes.
            if overlay.isAnimated { points.removeFirst() }
            guard points.contains(where: { !isInside(guide, x: $0.0, y: $0.1) }) else { continue }
            let words = style.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let shown = words.isEmpty ? "A title" : "\"\(String(words.prefix(24)))\""
            result.append(DoctorFinding(
                kind: .textOutsideSafeArea, severity: .warning,
                title: "\(shown) sits near the edge",
                detail: guide == .shortVideo
                    ? "Its middle is in the part of the picture that short-video apps cover with their own buttons and captions."
                    : "Its middle is in the outer margin, where some screens cut the picture off.",
                target: .overlay(overlay.id),
                fix: .moveIntoSafeArea(overlayID: overlay.id),
                id: "textOutsideSafeArea-\(overlay.id.uuidString)"
            ))
        }
        return result
    }

    // MARK: Bars

    /// Clips whose picture leaves empty bars because its shape differs from
    /// the frame and it is set to show whole.
    static func clipsLeavingBars(_ project: Project) -> [Clip] {
        project.timeline.clips.filter { clip in
            guard let item = project.mediaItem(for: clip), item.pixelWidth > 0, item.pixelHeight > 0 else {
                return false
            }
            guard clip.framing.mode == .fit, clip.motion == nil, clip.framing.zoom <= 1.0001 else { return false }
            let geometry = PictureGeometry(
                pixelWidth: item.pixelWidth, pixelHeight: item.pixelHeight,
                framing: clip.framing, canvasAspect: project.canvas.aspect
            )
            let size = geometry.size(zoom: 1)
            return size.width < 1 - barsTolerance || size.height < 1 - barsTolerance
        }
    }

    private static func bars(_ project: Project) -> [DoctorFinding] {
        let affected = clipsLeavingBars(project)
        guard let first = affected.first else { return [] }
        let count = affected.count
        return [DoctorFinding(
            kind: .bars, severity: .note,
            title: count == 1 ? "One clip leaves black bars" : "\(count) clips leave black bars",
            detail: "Their shape differs from the \(project.canvas.title) frame and they are shown whole. Filling the frame crops the edges instead; Pan/Zoom then chooses which part shows.",
            target: .clip(first.id),
            fix: .fillFrame(clipIDs: affected.map(\.id)),
            id: "bars"
        )]
    }

    // MARK: Pictures

    private static func pictures(_ project: Project, facts: DoctorFacts) -> [DoctorFinding] {
        var result: [DoctorFinding] = []
        for (index, clip) in project.timeline.clips.enumerated() {
            guard let frames = facts.clips[clip.id]?.frames, !frames.isEmpty else { continue }
            let number = index + 1
            let brightest = frames.map(\.brightness).max() ?? 0
            let average = frames.map(\.brightness).reduce(0, +) / Double(frames.count)
            if brightest < blackBrightness {
                result.append(DoctorFinding(
                    kind: .blackClip, severity: .warning,
                    title: "Clip \(number) is black",
                    detail: "Every frame looked at is black or nearly so. If that is not intended, trim or delete it.",
                    target: .clip(clip.id), fix: nil, id: "blackClip-\(clip.id.uuidString)"
                ))
                continue
            }
            // What the viewer sees includes the exposure already added.
            if average < darkBrightness, clip.look.exposure < 0.4, clip.look.brightness < 0.1 {
                result.append(DoctorFinding(
                    kind: .darkClip, severity: .note,
                    title: "Clip \(number) is dark",
                    detail: "The picture is dim throughout. Brighten raises its exposure; Adjust has finer controls.",
                    target: .clip(clip.id), fix: .brighten(clipID: clip.id), id: "darkClip-\(clip.id.uuidString)"
                ))
                continue
            }
            let soft = frames.allSatisfy { frame in
                frame.spread >= softMinimumSpread && frame.detail < softDetailRatio * frame.spread
            }
            if soft {
                result.append(DoctorFinding(
                    kind: .softClip, severity: .note,
                    title: "Clip \(number) may be out of focus",
                    detail: "The frames looked at have shapes but no crisp edges. This is a rough check: look at the clip before deciding.",
                    target: .clip(clip.id), fix: nil, id: "softClip-\(clip.id.uuidString)"
                ))
            }
        }
        return result
    }

    // MARK: Sound

    /// Whether anything in the project can be heard, going by its settings
    /// alone (what the files hold is measured separately).
    static func hasAudibleSound(_ project: Project) -> Bool {
        // Muted rows are silent and hidden rows are left out, exactly as
        // the preview and the export treat them.
        let timeline = project.timeline.rendered()
        let clips = timeline.clips.contains { clip in
            guard let item = project.mediaItem(for: clip), item.hasAudio else { return false }
            return !clip.isMuted && clip.volume > 0 && !clip.isFreezeFrame
        }
        if clips { return true }
        if timeline.audioClips.contains(where: { !$0.isMuted && $0.volume > 0 }) { return true }
        return timeline.overlays.contains { overlay in
            guard let mediaID = overlay.videoMediaID, let item = project.mediaItem(id: mediaID), item.hasAudio else {
                return false
            }
            return !overlay.isMuted && overlay.volume > 0
        }
    }

    /// The longest unbroken silent stretch, in seconds.
    static func longestSilence(_ sound: SoundMeasure) -> Double {
        var longest = 0
        var run = 0
        for level in sound.levels {
            if level < silenceLevel {
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
            }
        }
        return Double(longest) * sound.windowSeconds
    }

    /// The average loudness of the moments when something is heard, or nil
    /// when nothing is.
    static func heardLoudness(_ sound: SoundMeasure) -> Double? {
        let heard = sound.levels.filter { $0 >= heardLevel }
        guard !heard.isEmpty else { return nil }
        return Double(heard.reduce(0, +)) / Double(heard.count)
    }

    private static func sound(_ project: Project, facts: DoctorFacts) -> [DoctorFinding] {
        var result: [DoctorFinding] = []
        guard hasAudibleSound(project) else {
            return [DoctorFinding(
                kind: .noSound, severity: .note,
                title: "The video has no sound",
                detail: "Nothing on the timeline can be heard: every clip is silent, muted or turned down. If that is intended, nothing needs doing.",
                target: nil, fix: nil, id: "noSound"
            )]
        }
        var loudness: [(clip: Clip, number: Int, level: Double)] = []
        let mainMuted = project.timeline.state(of: .main).isMuted
        for (index, clip) in project.timeline.clips.enumerated() {
            guard let sound = facts.clips[clip.id]?.sound, !sound.levels.isEmpty else { continue }
            guard !clip.isMuted, clip.volume > 0, !mainMuted else { continue }
            let number = index + 1
            if sound.clippedShare > clippedShare {
                result.append(DoctorFinding(
                    kind: .distortedSound, severity: .warning,
                    title: "The sound of clip \(number) is distorted",
                    detail: "Its loudest moments were recorded past the limit and are cut off. Turning the clip down makes it less harsh but cannot restore it.",
                    target: .clip(clip.id), fix: nil, id: "distortedSound-\(clip.id.uuidString)"
                ))
            }
            let silence = longestSilence(sound)
            let whole = Double(sound.levels.count) * sound.windowSeconds
            if silence >= whole - sound.windowSeconds, whole >= 1 {
                result.append(DoctorFinding(
                    kind: .silentClip, severity: .note,
                    title: "Clip \(number) is silent",
                    detail: "It has a sound track, but nothing can be heard in it.",
                    target: .clip(clip.id), fix: nil, id: "silentClip-\(clip.id.uuidString)"
                ))
            } else if silence >= longSilenceSeconds {
                result.append(DoctorFinding(
                    kind: .longSilence, severity: .note,
                    title: "Clip \(number) has \(Int(silence.rounded())) seconds of silence",
                    detail: "If it is a pause you do not want, Sound has a tool that cuts the silent parts out.",
                    target: .clip(clip.id), fix: nil, id: "longSilence-\(clip.id.uuidString)"
                ))
            }
            if let heard = heardLoudness(sound) {
                loudness.append((clip, number, heard * clip.volume))
            }
        }
        if let quietest = loudness.min(by: { $0.level < $1.level }),
           let loudest = loudness.max(by: { $0.level < $1.level }),
           quietest.clip.id != loudest.clip.id, quietest.level > 0,
           loudest.level / quietest.level >= unevenRatio {
            result.append(DoctorFinding(
                kind: .unevenVolume, severity: .note,
                title: "Clip \(quietest.number) is much quieter than clip \(loudest.number)",
                detail: "Viewers would have to change the volume between them. Raise the quiet clip or lower the loud one with the volume slider.",
                target: .clip(quietest.clip.id), fix: nil, id: "unevenVolume"
            ))
        }
        return result
    }

    // MARK: Fixes

    /// Makes the change a fix stands for. Returns false when there was
    /// nothing to change.
    @discardableResult
    static func apply(_ fix: DoctorFix, to project: Project, in timeline: inout Timeline) throws -> Bool {
        let before = timeline
        switch fix {
        case .moveIntoSafeArea(let overlayID):
            guard var overlay = timeline.overlays.first(where: { $0.id == overlayID }) else { return false }
            let guide = safeGuide(for: project)
            let base = moved(into: guide, x: overlay.centerX, y: overlay.centerY)
            overlay.centerX = base.x
            overlay.centerY = base.y
            overlay.keyframes = overlay.keyframes.map { keyframe in
                var copy = keyframe
                let point = moved(into: guide, x: keyframe.state.centerX, y: keyframe.state.centerY)
                copy.state.centerX = point.x
                copy.state.centerY = point.y
                return copy
            }
            try TimelineEditor.updateOverlay(overlay, in: &timeline)
        case .fillFrame(let clipIDs):
            for id in clipIDs {
                guard var clip = timeline.clips.first(where: { $0.id == id }),
                      let item = project.mediaItem(for: clip) else { continue }
                clip.framing.mode = .fill
                let geometry = PictureGeometry(
                    pixelWidth: item.pixelWidth, pixelHeight: item.pixelHeight,
                    framing: clip.framing, canvasAspect: project.canvas.aspect
                )
                clip.framing.box = geometry.clamped(clip.framing.box)
                if let motion = clip.motion {
                    clip.motion = geometry.clamped(motion)
                }
                try TimelineEditor.updateClip(clip, in: &timeline)
            }
        case .brighten(let clipID):
            guard var clip = timeline.clips.first(where: { $0.id == clipID }) else { return false }
            clip.look.exposure += brightenStops
            clip.look = clip.look.clamped()
            try TimelineEditor.updateClip(clip, in: &timeline)
        }
        return timeline != before
    }
}

/// What a finished file should be, and whether it is.
struct ExportExpectation: Equatable, Sendable {
    var width: Int
    var height: Int
    var durationSeconds: Double
    var frameRate: Int
    var hasSound: Bool

    init(project: Project, settings: ExportSettings) {
        let size = project.canvas.renderSize(shortSide: settings.resolution.shortSide)
        width = size.width
        height = size.height
        durationSeconds = project.timeline.duration.seconds
        frameRate = settings.frameRate
        hasSound = ProjectDoctor.hasAudibleSound(project)
    }

    init(width: Int, height: Int, durationSeconds: Double, frameRate: Int, hasSound: Bool) {
        self.width = width
        self.height = height
        self.durationSeconds = durationSeconds
        self.frameRate = frameRate
        self.hasSound = hasSound
    }

    /// One line for each way the file differs from what was asked for.
    /// Empty means the size, length, frame rate and sound all match.
    func differences(from info: ExportedFileInfo) -> [String] {
        var result: [String] = []
        if info.width != width || info.height != height {
            result.append("The picture is \(info.width) × \(info.height), not \(width) × \(height).")
        }
        // Encoders round the length to whole frames and sound packets.
        let allowed = max(0.15, 3.0 / Double(max(frameRate, 1)))
        if abs(info.durationSeconds - durationSeconds) > allowed {
            result.append(String(
                format: "The file lasts %.2f s and the project %.2f s.", info.durationSeconds, durationSeconds
            ))
        }
        if abs(info.frameRate - Double(frameRate)) > 1 {
            result.append(String(format: "The frame rate is %.0f fps, not %d.", info.frameRate, frameRate))
        }
        if hasSound && !info.hasAudio {
            result.append("The project has sound but the file has none.")
        }
        if info.fileSizeBytes <= 0 {
            result.append("The file is empty.")
        }
        return result
    }
}
