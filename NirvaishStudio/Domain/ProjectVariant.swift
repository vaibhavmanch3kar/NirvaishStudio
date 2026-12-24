import Foundation

// MultiPublish: one project made into separate projects for other platforms.
// Each version is a project of its own that can be edited freely; the
// original is only read.

/// How pictures are placed when a version has a different shape.
enum VariantFraming: String, CaseIterable, Identifiable, Sendable {
    /// Pictures cover the frame; what does not fit is cropped.
    case fill
    /// Pictures are shown whole, with bars where the shapes differ.
    case fit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fill: return "Fill the frame"
        case .fit: return "Show the whole picture"
        }
    }

    var detail: String {
        switch self {
        case .fill: return "Crops the edges that do not fit. Pan/Zoom chooses which part shows."
        case .fit: return "Nothing is cropped. Bars appear where the shapes differ."
        }
    }
}

enum ProjectVariant {
    /// The platforms a version can be made for, in the order they are shown.
    static let targetIDs = ["youtube", "shorts", "reels", "status", "square", "portraitPost"]

    static var targets: [CreatorPreset] {
        targetIDs.compactMap { CreatorPreset.find($0) }
    }

    /// Whether the project already has this target's shape and margins, so a
    /// version would be a plain copy.
    static func isSameShape(_ project: Project, as preset: CreatorPreset) -> Bool {
        project.canvas == preset.canvas
    }

    static func name(of project: Project, for preset: CreatorPreset) -> String {
        "\(project.name) – \(preset.title)"
    }

    /// How much titles shrink when the frame becomes narrower. A title's
    /// size is a share of the frame's height, so the same size is wider
    /// against a narrower frame; long titles wrap, and this keeps them from
    /// taking over the picture. Never enlarges and never goes below 60 %.
    static func textScale(from old: CanvasPreset, to new: CanvasPreset) -> Double {
        guard old.aspect > 0, new.aspect > 0, new.aspect < old.aspect else { return 1 }
        return max(0.6, (new.aspect / old.aspect).squareRoot())
    }

    /// The project as it should be for another platform: the new shape and
    /// margins, pictures placed for it, titles kept inside the safe area.
    /// The id is unchanged; saving it as a new project gives it one.
    static func make(from project: Project, for preset: CreatorPreset, framing: VariantFraming) -> Project {
        var copy = project
        copy.name = name(of: project, for: preset)
        copy.canvas = preset.canvas
        copy.presetID = preset.id
        copy.guide = preset.guide
        guard preset.canvas != project.canvas else { return copy }

        let aspect = preset.canvas.aspect
        for index in copy.timeline.tracks.indices {
            for clipIndex in copy.timeline.tracks[index].clips.indices {
                var clip = copy.timeline.tracks[index].clips[clipIndex]
                guard let item = project.mediaItem(for: clip) else { continue }
                clip.framing.mode = framing == .fill ? .fill : .fit
                let geometry = PictureGeometry(
                    pixelWidth: item.pixelWidth, pixelHeight: item.pixelHeight,
                    framing: clip.framing, canvasAspect: aspect
                )
                clip.framing.box = geometry.clamped(clip.framing.box)
                if let motion = clip.motion {
                    clip.motion = geometry.clamped(motion)
                }
                copy.timeline.tracks[index].clips[clipIndex] = clip
            }
        }

        let scale = textScale(from: project.canvas, to: preset.canvas)
        let guide = preset.guide == .none ? SafeGuide.titleSafe : preset.guide
        copy.timeline.overlays = copy.timeline.overlays.map { overlay in
            guard case .text = overlay.content else { return overlay }
            var item = overlay
            func placed(_ state: OverlayState) -> OverlayState {
                var result = state
                result.size = min(
                    max(state.size * scale, Overlay.textSizeRange.lowerBound), Overlay.textSizeRange.upperBound
                )
                let point = ProjectDoctor.moved(into: guide, x: state.centerX, y: state.centerY)
                result.centerX = point.x
                result.centerY = point.y
                return result
            }
            item.baseState = placed(overlay.baseState)
            item.keyframes = overlay.keyframes.map { keyframe in
                var changed = keyframe
                changed.state = placed(keyframe.state)
                return changed
            }
            return item
        }
        return copy
    }
}
