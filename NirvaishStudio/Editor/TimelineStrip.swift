import SwiftUI
import UIKit

/// The scrolling row of clips. The playhead stays fixed in the middle and the
/// clips slide underneath it: dragging scrubs, pinching zooms, tapping a clip
/// selects it, and dragging a selected clip's edge trims it.
struct TimelineStrip: View {
    let model: EditorViewModel

    @State private var position = ScrollPosition(edge: .leading)
    @State private var userIsScrolling = false
    @State private var zoomStart: CGFloat?

    private let clipHeight: CGFloat = 56

    var body: some View {
        GeometryReader { geometry in
            let sidePadding = geometry.size.width / 2
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: sidePadding)
                    ForEach(model.project.timeline.clips) { clip in
                        ClipCell(
                            clip: clip,
                            mediaURL: model.mediaURL(for: clip),
                            width: CGFloat(clip.duration.seconds) * model.pixelsPerSecond,
                            height: clipHeight,
                            pixelsPerSecond: model.pixelsPerSecond,
                            isSelected: clip.id == model.selectedClipID,
                            onTap: {
                                model.selectedClipID = (model.selectedClipID == clip.id) ? nil : clip.id
                            },
                            onTrimBegan: { model.beginTrim() },
                            onTrimChanged: { edge, deltaSeconds in
                                model.updateTrim(clipID: clip.id, edge: edge, deltaSeconds: deltaSeconds)
                            },
                            onTrimEnded: { model.endTrim() }
                        )
                    }
                    Color.clear.frame(width: sidePadding)
                }
                .frame(height: geometry.size.height)
                .contentShape(Rectangle())
                .onTapGesture {
                    model.selectedClipID = nil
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
                    .fill(Color.white)
                    .frame(width: 2)
                    .padding(.vertical, 4)
                    .shadow(radius: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: 88)
        .background(Theme.panel)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.timeline")
    }
}

private struct ClipCell: View {
    let clip: Clip
    let mediaURL: URL?
    let width: CGFloat
    let height: CGFloat
    let pixelsPerSecond: CGFloat
    let isSelected: Bool
    let onTap: () -> Void
    let onTrimBegan: () -> Void
    let onTrimChanged: (TrimEdge, Double) -> Void
    let onTrimEnded: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Theme.clipFill
            if let mediaURL {
                ThumbnailRow(
                    url: mediaURL,
                    sourceStart: clip.sourceStart.seconds,
                    duration: clip.duration.seconds,
                    width: width,
                    height: height
                )
            }
            if width > 44 {
                HStack(spacing: 3) {
                    if clip.isMuted || clip.volume == 0 {
                        Image(systemName: "speaker.slash.fill")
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
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Clip, \(clip.duration.shortLabel)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("editor.clip")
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
