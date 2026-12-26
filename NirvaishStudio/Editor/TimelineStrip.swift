import SwiftUI
import UIKit

/// The scrolling timeline. The playhead stays fixed in the middle and the
/// content slides underneath it: dragging scrubs, pinching zooms, tapping an
/// item selects it. A tap while the video plays stops it at the tapped
/// moment. Titles and photos sit in rows above the video; added
/// audio sits in rows below it.
struct TimelineStrip: View {
    let model: EditorViewModel
    /// Lower rows, for a phone on its side where height is short.
    var compact = false
    /// The join before this clip was tapped.
    var onJoinTap: (UUID) -> Void = { _ in }

    @State private var position = ScrollPosition(edge: .leading)
    /// How far the content has been scrolled, for the ruler and the line
    /// that shows where a dragged edge has caught.
    @State private var offsetX: CGFloat = 0
    @State private var userIsScrolling = false
    @State private var zoomStart: CGFloat?

    private var clipHeight: CGFloat { compact ? 46 : 56 }
    private var laneHeight: CGFloat { compact ? 22 : 26 }
    private var laneSpacing: CGFloat { compact ? 3 : 4 }

    private var overlayLanes: Int { model.project.timeline.overlayLaneCount }
    private var audioLanes: Int { model.project.timeline.audioLaneCount }

    private var rulerHeight: CGFloat { compact ? 14 : 16 }
    /// The column of row buttons at the left end.
    static func headerWidth(compact: Bool) -> CGFloat { compact ? 28 : 32 }
    private var headerWidth: CGFloat { Self.headerWidth(compact: compact) }

    private var stripHeight: CGFloat {
        (compact ? 16 : 24) + clipHeight + CGFloat(overlayLanes + audioLanes) * (laneHeight + laneSpacing)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Theme.rail.opacity(0.55).frame(width: headerWidth)
                TimelineRulerView(
                    offset: offsetX,
                    pixelsPerSecond: model.pixelsPerSecond,
                    duration: model.duration.seconds
                )
            }
            .frame(height: rulerHeight)
            HStack(spacing: 0) {
                rowHeaders
                rows
            }
            .frame(height: stripHeight)
        }
        .glassBand(tint: 0.8)
        // Nothing may be edited or scrubbed while a voice-over is recorded.
        .allowsHitTesting(!model.isRecordingVoice)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.timeline")
    }

    /// One button per row, lined up with the rows beside it. It shows what
    /// is switched on for the row and opens the switches.
    private var rowHeaders: some View {
        let timeline = model.project.timeline
        return VStack(spacing: laneSpacing) {
            ForEach(timeline.rows, id: \.self) { row in
                RowHeader(
                    row: row,
                    state: timeline.state(of: row),
                    hasSound: timeline.rowHasSound(row),
                    canHide: timeline.rowCanBeHidden(row),
                    size: CGSize(width: headerWidth, height: row == .main ? clipHeight : laneHeight),
                    onLock: { model.setRowLocked($0, row) },
                    onMute: { model.setRowMuted($0, row) },
                    onHide: { model.setRowHidden($0, row) }
                )
                .frame(width: headerWidth, height: row == .main ? clipHeight : laneHeight)
            }
        }
        .frame(width: headerWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.rail.opacity(0.55))
    }

    private var rows: some View {
        GeometryReader { geometry in
            let sidePadding = geometry.size.width / 2
            let pps = model.pixelsPerSecond
            let rowWidth = sidePadding * 2 + CGFloat(model.duration.seconds) * pps
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: laneSpacing) {
                    // Highest row first, because it is drawn on top in the video.
                    ForEach((0..<overlayLanes).reversed(), id: \.self) { lane in
                        laneRow(width: rowWidth, state: model.rowState(.overlay(lane))) {
                            ForEach(model.project.timeline.overlays.filter { $0.lane == lane }) { overlay in
                                LaneItemCell(
                                    title: model.title(for: overlay),
                                    systemImage: overlay.kindSymbol,
                                    color: overlay.isText ? Theme.textItem : (overlay.isVideo ? Theme.videoItem : Theme.imageItem),
                                    kindLabel: overlay.kindName,
                                    width: CGFloat(overlay.duration.seconds) * pps,
                                    height: laneHeight,
                                    pixelsPerSecond: pps,
                                    isSelected: model.selection == .overlay(overlay.id),
                                    identifier: "editor.overlayItem",
                                    onTap: { x in
                                        tap(.overlay(overlay.id), atSeconds: overlay.start.seconds + Double(x / pps))
                                    },
                                    onBegan: { model.beginInteractiveEdit() },
                                    onMove: { model.updateMove(.overlay(overlay.id), deltaSeconds: $0) },
                                    onTrim: { model.updateItemTrim(.overlay(overlay.id), edge: $0, deltaSeconds: $1) },
                                    onEnded: { model.endInteractiveEdit() },
                                    sound: nil
                                )
                                .offset(x: sidePadding + CGFloat(overlay.start.seconds) * pps)
                            }
                        }
                    }

                    // Clips are placed by their start time, because during a
                    // transition two neighbours share the same stretch.
                    laneRow(width: rowWidth, height: clipHeight, state: model.rowState(.main)) {
                        ForEach(Array(model.project.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                            ClipCell(
                                clip: clip,
                                mediaURL: model.mediaURL(for: clip),
                                mediaDuration: soundLength(of: clip),
                                width: CGFloat(clip.duration.seconds) * pps,
                                height: clipHeight,
                                pixelsPerSecond: pps,
                                isSelected: model.selection == .clip(clip.id),
                                onTap: { x in
                                    let start = model.project.timeline.startTime(ofClipAt: index).seconds
                                    tap(.clip(clip.id), atSeconds: start + Double(x / pps))
                                },
                                onTrimBegan: { model.beginInteractiveEdit() },
                                onTrimChanged: { edge, deltaSeconds in
                                    model.updateTrim(clipID: clip.id, edge: edge, deltaSeconds: deltaSeconds)
                                },
                                onTrimEnded: { model.endInteractiveEdit() }
                            )
                            .offset(x: sidePadding + CGFloat(model.project.timeline.startTime(ofClipAt: index).seconds) * pps)
                        }
                        // A button on every join opens its transition.
                        ForEach(Array(model.project.timeline.clips.enumerated()), id: \.element.id) { index, clip in
                            if showsJoin(beforeClipAt: index, pixelsPerSecond: pps) {
                                JoinButton(transition: clip.transitionIn) { onJoinTap(clip.id) }
                                    .offset(x: sidePadding + joinCentre(beforeClipAt: index) * pps - 14)
                            }
                        }
                    }

                    ForEach(0..<audioLanes, id: \.self) { lane in
                        laneRow(width: rowWidth, state: model.rowState(.audio(lane))) {
                            ForEach(model.project.timeline.audioClips.filter { $0.lane == lane }) { audio in
                                LaneItemCell(
                                    title: model.title(for: audio),
                                    systemImage: audio.isMuted || audio.volume == 0 || model.rowState(.audio(lane)).isMuted
                                        ? "speaker.slash.fill" : "music.note",
                                    color: Theme.audioItem,
                                    kindLabel: "Audio",
                                    width: CGFloat(audio.duration.seconds) * pps,
                                    height: laneHeight,
                                    pixelsPerSecond: pps,
                                    isSelected: model.selection == .audio(audio.id),
                                    identifier: "editor.audioItem",
                                    onTap: { x in
                                        tap(.audio(audio.id), atSeconds: audio.start.seconds + Double(x / pps))
                                    },
                                    onBegan: { model.beginInteractiveEdit() },
                                    onMove: { model.updateMove(.audio(audio.id), deltaSeconds: $0) },
                                    onTrim: { model.updateItemTrim(.audio(audio.id), edge: $0, deltaSeconds: $1) },
                                    onEnded: { model.endInteractiveEdit() },
                                    sound: sound(of: audio)
                                )
                                .offset(x: sidePadding + CGFloat(audio.start.seconds) * pps)
                            }
                        }
                    }
                }
                .frame(height: geometry.size.height)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    tap(nil, atSeconds: Double((point.x - sidePadding) / pps))
                }
            }
            .scrollPosition($position)
            .onScrollPhaseChange { _, newPhase in
                let active = newPhase == .tracking || newPhase == .interacting || newPhase == .decelerating
                if active && !userIsScrolling {
                    model.pause()
                }
                userIsScrolling = active
            }
            .onScrollGeometryChange(for: CGFloat.self) { scrollGeometry in
                scrollGeometry.contentOffset.x
            } action: { _, offset in
                offsetX = offset
                guard userIsScrolling else { return }
                model.scrub(to: MediaTime(seconds: Double(offset / model.pixelsPerSecond)))
            }
            .onChange(of: model.playhead) { _, newValue in
                guard !userIsScrolling else { return }
                position.scrollTo(x: CGFloat(newValue.seconds) * model.pixelsPerSecond)
            }
            .onChange(of: model.pixelsPerSecond) { _, newValue in
                position.scrollTo(x: CGFloat(model.playhead.seconds) * newValue)
            }
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        let start = zoomStart ?? model.pixelsPerSecond
                        zoomStart = start
                        let range = EditorViewModel.zoomRange
                        model.pixelsPerSecond = min(max(start * value.magnification, range.lowerBound), range.upperBound)
                    }
                    .onEnded { _ in
                        zoomStart = nil
                    }
            )
            .overlay {
                // The playhead.
                RoundedRectangle(cornerRadius: 1)
                    .fill(Theme.ink)
                    .frame(width: 2)
                    .padding(.vertical, 4)
                    .shadow(radius: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                // Where the edge being dragged has caught.
                if let guide = model.snapGuide {
                    Rectangle()
                        .fill(Theme.accent)
                        .frame(width: 2)
                        .offset(x: CGFloat(guide.seconds) * pps - offsetX)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    /// A join gets its button when both clips are wide enough to leave room
    /// for it, and neither is selected (its trim handle sits there then).
    private func showsJoin(beforeClipAt index: Int, pixelsPerSecond: CGFloat) -> Bool {
        let clips = model.project.timeline.clips
        guard index > 0, index < clips.count, !model.rowState(.main).isLocked else { return false }
        let before = clips[index - 1]
        let after = clips[index]
        if model.selection == .clip(before.id) || model.selection == .clip(after.id) { return false }
        let narrowest = min(before.duration.seconds, after.duration.seconds) * Double(pixelsPerSecond)
        return narrowest >= 36
    }

    /// The middle of the join before a clip, in seconds.
    private func joinCentre(beforeClipAt index: Int) -> CGFloat {
        let timeline = model.project.timeline
        let start = timeline.startTime(ofClipAt: index).seconds
        return CGFloat(start + timeline.overlap(beforeClipAt: index).seconds / 2)
    }

    /// The length of a clip's file when its sound is worth drawing.
    private func soundLength(of clip: Clip) -> MediaTime? {
        guard !clip.isFreezeFrame, !clip.isMuted, clip.volume > 0, !model.rowState(.main).isMuted,
              let file = model.mediaFile(id: clip.mediaID), file.hasAudio else { return nil }
        return file.duration
    }

    private func sound(of audio: AudioClip) -> LaneSound? {
        guard let file = model.mediaFile(id: audio.mediaID) else { return nil }
        return LaneSound(
            url: file.url, mediaDuration: file.duration,
            sourceStart: audio.sourceStart.seconds, sourceDuration: audio.duration.seconds
        )
    }

    /// A tap on an item, or on an empty part of the timeline, at a time
    /// measured from the start of the video.
    private func tap(_ target: EditorSelection?, atSeconds seconds: Double) {
        model.tapTimeline(target, at: MediaTime(seconds: seconds))
    }

    /// One row of freely placed items, as wide as the whole timeline.
    private func laneRow<Content: View>(
        width: CGFloat, height: CGFloat? = nil, state: RowState = RowState(),
        @ViewBuilder content: () -> Content
    ) -> some View {
        let rowHeight = height ?? laneHeight
        return ZStack(alignment: .leading) {
            // A locked row is faintly lit along its whole length.
            (state.isLocked ? Theme.ink.opacity(0.06) : Color.clear)
                .frame(width: width, height: rowHeight)
            content()
        }
        .frame(width: width, height: rowHeight, alignment: .leading)
        // Hidden rows fade most; muted ones a little.
        .opacity(state.isHidden ? 0.35 : (state.isMuted ? 0.7 : 1))
        // Nothing on a locked row can be picked up.
        .allowsHitTesting(!state.isLocked)
    }
}

/// The sound drawn inside an audio clip on its row.
struct LaneSound {
    let url: URL
    let mediaDuration: MediaTime
    let sourceStart: Double
    let sourceDuration: Double
}

/// A title, photo or audio clip on its row. Tap to select; once selected,
/// drag it to move it in time, or drag the handles at its ends to change
/// when it starts and stops.
private struct LaneItemCell: View {
    let title: String
    let systemImage: String
    let color: Color
    let kindLabel: String
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let isSelected: Bool
    let identifier: String
    /// Tapped this far from the item's left edge.
    let onTap: (CGFloat) -> Void
    let onBegan: () -> Void
    let onMove: (Double) -> Void
    let onTrim: (TrimEdge, Double) -> Void
    let onEnded: () -> Void
    let sound: LaneSound?

    @State private var isDragging = false

    /// The drawing and the gestures. Kept apart from the accessibility
    /// modifiers so the compiler can type-check each half.
    private var cell: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            if width > 60 {
                Text(title)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .font(.caption2)
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(width: max(width, 4), height: height, alignment: .leading)
        .background {
            ZStack {
                color
                if let sound {
                    WaveformStrip(
                        url: sound.url, mediaDuration: sound.mediaDuration,
                        sourceStart: sound.sourceStart, sourceDuration: sound.sourceDuration,
                        width: max(width, 4), height: height - 6
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(isSelected ? Theme.ink : Color.black.opacity(0.4), lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { onTap($0.x) }
        .highPriorityGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { value in
                    if !isDragging {
                        isDragging = true
                        onBegan()
                    }
                    onMove(Double(value.translation.width / pixelsPerSecond))
                }
                .onEnded { _ in
                    isDragging = false
                    onEnded()
                },
            // Only a selected item moves; otherwise the drag scrolls the timeline.
            including: isSelected ? .all : .subviews
        )
        .overlay(alignment: .leading) {
            if isSelected {
                TrimHandle(edge: .leading, pixelsPerSecond: pixelsPerSecond, height: height,
                           onBegan: onBegan, onChanged: onTrim, onEnded: onEnded)
                    .offset(x: -24)
            }
        }
        .overlay(alignment: .trailing) {
            if isSelected {
                TrimHandle(edge: .trailing, pixelsPerSecond: pixelsPerSecond, height: height,
                           onBegan: onBegan, onChanged: onTrim, onEnded: onEnded)
                    .offset(x: 24)
            }
        }
    }

    var body: some View {
        // One element, like a clip: its trim handles are offered as actions.
        cell
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(kindLabel): \(title)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(identifier)
        // The same edits as dragging, for people who cannot drag.
        .accessibilityAction(named: "Move half a second earlier") { nudgeMove(-0.5) }
        .accessibilityAction(named: "Move half a second later") { nudgeMove(0.5) }
        .accessibilityAction(named: "Trim half a second off the start") { nudgeTrim(.leading, 0.5) }
        .accessibilityAction(named: "Trim half a second off the end") { nudgeTrim(.trailing, -0.5) }
        .accessibilityAction(named: "Make half a second longer") { nudgeTrim(.trailing, 0.5) }
    }

    private func nudgeMove(_ seconds: Double) {
        onBegan()
        onMove(seconds)
        onEnded()
    }

    private func nudgeTrim(_ edge: TrimEdge, _ seconds: Double) {
        onBegan()
        onTrim(edge, seconds)
        onEnded()
    }
}

private struct ClipCell: View {
    let clip: Clip
    let mediaURL: URL?
    /// The length of the file, when the clip has sound to draw.
    let mediaDuration: MediaTime?
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let isSelected: Bool
    /// Tapped this far from the clip's left edge.
    let onTap: (CGFloat) -> Void
    let onTrimBegan: () -> Void
    let onTrimChanged: (TrimEdge, Double) -> Void
    let onTrimEnded: () -> Void

    private var cell: some View {
        ZStack(alignment: .bottomLeading) {
            Theme.clipFill
            if let mediaURL {
                ThumbnailRow(
                    url: mediaURL,
                    sourceStart: clip.sourceStart.seconds,
                    duration: clip.sourceDuration.seconds,
                    width: width,
                    height: height
                )
            }
            if let mediaURL, let mediaDuration {
                // The clip's own sound, along its lower edge.
                WaveformStrip(
                    url: mediaURL, mediaDuration: mediaDuration,
                    sourceStart: clip.sourceStart.seconds, sourceDuration: clip.sourceDuration.seconds,
                    width: max(width, 2), height: 14
                )
                .background(Color.black.opacity(0.35))
            }
            if width > 44 {
                HStack(spacing: 3) {
                    if clip.isMuted || clip.volume == 0 {
                        Image(systemName: "speaker.slash.fill")
                    }
                    if clip.isFreezeFrame {
                        Image(systemName: "pause.rectangle")
                    } else if clip.speedRamp != nil {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                    } else if clip.speed != 1 {
                        Text(String(format: "%gx", (clip.speed * 100).rounded() / 100))
                    }
                    if clip.isReversed {
                        Image(systemName: "backward.fill")
                    }
                    Text(clip.duration.shortLabel)
                }
                .font(.caption2.monospacedDigit())
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(.white)
                .padding(3)
            }
        }
        .frame(width: max(width, 2), height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isSelected ? Theme.accent : Color.black.opacity(0.6), lineWidth: isSelected ? 3 : 1)
                // A soft glow marks the selected clip. Only the outline
                // casts it, so the pictures inside are not redrawn for it.
                .shadow(color: isSelected ? Theme.accent.opacity(0.7) : .clear, radius: isSelected ? 5 : 0)
        }
        .overlay(alignment: .leading) {
            if isSelected {
                TrimHandle(edge: .leading, pixelsPerSecond: pixelsPerSecond, height: height,
                           onBegan: onTrimBegan, onChanged: onTrimChanged, onEnded: onTrimEnded)
            }
        }
        .overlay(alignment: .trailing) {
            if isSelected {
                TrimHandle(edge: .trailing, pixelsPerSecond: pixelsPerSecond, height: height,
                           onBegan: onTrimBegan, onChanged: onTrimChanged, onEnded: onTrimEnded)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { onTap($0.x) }
    }

    private var spokenName: String {
        var parts = [clip.isFreezeFrame ? "Still frame" : "Clip", clip.duration.shortLabel]
        if clip.speedRamp != nil { parts.append("changing speed") }
        if clip.isReversed { parts.append("playing backwards") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        cell
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenName)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("editor.clip")
        // The trim handles are drag-only, so the same edits are offered as
        // actions for people who cannot drag.
        .accessibilityAction(named: "Trim half a second off the start") { nudgeTrim(.leading, 0.5) }
        .accessibilityAction(named: "Put half a second back at the start") { nudgeTrim(.leading, -0.5) }
        .accessibilityAction(named: "Trim half a second off the end") { nudgeTrim(.trailing, -0.5) }
        .accessibilityAction(named: "Put half a second back at the end") { nudgeTrim(.trailing, 0.5) }
    }

    private func nudgeTrim(_ edge: TrimEdge, _ seconds: Double) {
        onTrimBegan()
        onTrimChanged(edge, seconds)
        onTrimEnded()
    }
}

private struct TrimHandle: View {
    let edge: TrimEdge
    let pixelsPerSecond: CGFloat
    let height: CGFloat
    let onBegan: () -> Void
    let onChanged: (TrimEdge, Double) -> Void
    let onEnded: () -> Void

    @State private var isDragging = false

    var body: some View {
        ZStack {
            Theme.accent
            Capsule()
                .fill(Color.black.opacity(0.6))
                .frame(width: 3, height: height * 0.4)
        }
        .frame(width: 18, height: height)
        // A wider invisible area so the handle is easy to grab.
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if !isDragging {
                        isDragging = true
                        onBegan()
                    }
                    onChanged(edge, Double(value.translation.width / pixelsPerSecond))
                }
                .onEnded { _ in
                    isDragging = false
                    onEnded()
                }
        )
        .accessibilityLabel(edge == .leading ? "Trim start" : "Trim end")
        .accessibilityIdentifier(edge == .leading ? "editor.trim.leading" : "editor.trim.trailing")
    }
}

/// Still frames spread across a clip, loaded only when the clip is on screen.
private struct ThumbnailRow: View {
    let url: URL
    let sourceStart: Double
    let duration: Double
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let count = max(1, min(40, Int((width / 48).rounded(.up))))
        let tileWidth = width / CGFloat(count)
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                ThumbnailTile(
                    url: url,
                    seconds: sourceStart + duration * (Double(index) + 0.5) / Double(count)
                )
                .frame(width: tileWidth, height: height)
                .clipped()
            }
        }
    }
}

private struct ThumbnailTile: View {
    let url: URL
    let seconds: Double

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.clear
            }
        }
        .task(id: "\(url.lastPathComponent)|\((seconds * 4).rounded())") {
            image = await ThumbnailProvider.shared.image(for: url, atSeconds: seconds)
        }
    }
}
