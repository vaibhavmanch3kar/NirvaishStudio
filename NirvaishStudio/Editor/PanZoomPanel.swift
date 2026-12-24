import SwiftUI
import UIKit

/// The Pan & Zoom controls for one clip: the Start and End positions with
/// the part of the picture each shows, the link between them, and Apply,
/// Cancel and Reset. Less common controls open under "More".
///
/// The framing itself is set on the preview, by pinching and dragging the
/// picture (`PanZoomSurface`). Every control changes the clip in the
/// project, so the preview and the exported video show the same thing.
struct PanZoomPanel: View {
    let model: EditorViewModel
    /// In the landscape workspace's side panel, where the width is fixed.
    var compact = false

    @State private var showMore = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let session = model.panZoom, let clip = model.panZoomClip {
            VStack(spacing: 8) {
                header(session: session, clip: clip)
                positions(session: session, clip: clip)
                if showMore {
                    more(session: session, clip: clip)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .tint(Theme.accent)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panZoom.panel")
        }
    }

    // MARK: Header

    private func header(session: PanZoomSession, clip: Clip) -> some View {
        HStack(spacing: 6) {
            Button {
                model.cancelPanZoom()
            } label: {
                // Tall enough to tap comfortably.
                Text("Cancel").lineLimit(1).fixedSize().frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(Theme.ink)
            .accessibilityIdentifier("panZoom.cancel")

            Menu {
                Button("Reset the Start position") { model.resetPanZoom(.start) }
                    .accessibilityIdentifier("panZoom.reset.start")
                Button("Reset the End position") { model.resetPanZoom(.end) }
                    .accessibilityIdentifier("panZoom.reset.end")
                Button("Reset everything", role: .destructive) { model.resetPanZoom(.all) }
                    .accessibilityIdentifier("panZoom.reset.all")
            } label: {
                // The side panel is narrow: a sign there, the word elsewhere.
                if compact {
                    Image(systemName: "arrow.counterclockwise").frame(minWidth: 22, minHeight: 32)
                } else {
                    Text("Reset").lineLimit(1).fixedSize().frame(minHeight: 32)
                }
            }
            .buttonStyle(.bordered)
            .tint(Theme.ink)
            .accessibilityLabel("Reset")
            .accessibilityIdentifier("panZoom.reset")

            Spacer(minLength: 4)

            Text(verbatim: "\(name(of: session.target)) \(model.panZoomBox(session.target, of: clip).percent)%")
                .font(.footnote.monospacedDigit().weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel("\(name(of: session.target)) position, zoom \(model.panZoomBox(session.target, of: clip).percent) percent")
                .accessibilityIdentifier("panZoom.zoom")

            Spacer(minLength: 4)

            Button {
                model.applyPanZoom()
            } label: {
                Text("Apply").lineLimit(1).fixedSize().frame(minHeight: 30)
            }
            .buttonStyle(PrimaryGlassButtonStyle())
            .accessibilityIdentifier("panZoom.apply")
        }
        .font(.subheadline)
        .frame(minHeight: 44)
    }

    private func name(of target: PanZoomTarget) -> String {
        switch target {
        case .start: return "Start"
        case .end: return "End"
        case .keyframe(let index): return "Position \(index + 1)"
        }
    }

    // MARK: Start, link, End

    private func positions(session: PanZoomSession, clip: Clip) -> some View {
        let linked = clip.motion == nil
        return HStack(alignment: .top, spacing: 8) {
            PanZoomThumbnail(model: model, clip: clip, target: .start, isSelected: session.target == .start)
            VStack(spacing: 2) {
                Button {
                    model.setPanZoomLinked(!linked)
                } label: {
                    Image(systemName: "equal")
                        .font(.body.weight(.bold))
                        .foregroundStyle(linked ? Color.white : Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(
                            linked ? AnyShapeStyle(Theme.accentStrong) : AnyShapeStyle(Theme.ink.opacity(0.14)),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Link the Start and End positions")
                .accessibilityValue(linked ? "Linked: the picture stays still" : "Not linked: the picture moves from Start to End")
                .accessibilityAddTraits(linked ? .isSelected : [])
                .accessibilityIdentifier("panZoom.link")
                Text(linked ? "Linked" : "Moving")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtle)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            PanZoomThumbnail(model: model, clip: clip, target: .end, isSelected: session.target == .end)
            Button {
                withAnimation(Theme.motion(reduced: reduceMotion)) { showMore.toggle() }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: showMore ? "chevron.down.circle.fill" : "slider.horizontal.3")
                        .font(.body)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    Text(showMore ? "Less" : "More")
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
            .buttonStyle(PressableStyle())
            .tint(Theme.ink)
            .accessibilityLabel(showMore ? "Hide the extra controls" : "Show the extra controls")
            .accessibilityIdentifier("panZoom.more")
        }
    }

    // MARK: More

    @ViewBuilder
    private func more(session: PanZoomSession, clip: Clip) -> some View {
        let content = VStack(spacing: 6) {
            zoomSlider(session: session, clip: clip)
            presetsAndClipboard(clip: clip)
            if let motion = clip.motion {
                movement(session: session, clip: clip, motion: motion)
                extraPositions(session: session, clip: clip, motion: motion)
            } else {
                Text("Start and End are linked, so the picture holds this framing. Tap the link button, or choose a ready-made move, to make it move.")
                    .font(.caption)
                    .foregroundStyle(Theme.subtle)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if compact {
            content
        } else {
            // Under the video and the timeline there is little height, so
            // the extra controls scroll in a short window.
            ScrollView(.vertical) { content }
                .frame(maxHeight: 176)
                .accessibilityIdentifier("panZoom.more.scroll")
        }
    }

    private func zoomSlider(session: PanZoomSession, clip: Clip) -> some View {
        let box = model.panZoomBox(session.target, of: clip)
        return sliderRow(
            title: "Zoom",
            value: Binding(get: { box.zoom * 100 }, set: { model.setPanZoomZoom($0 / 100) }),
            range: (ClipFraming.zoomRange.lowerBound * 100)...(ClipFraming.zoomRange.upperBound * 100),
            display: "\(box.percent)%",
            identifier: "panZoom.zoom.slider"
        )
    }

    private func sliderRow(
        title: String, value: Binding<Double>, range: ClosedRange<Double>, display: String, identifier: String
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.footnote)
                .frame(width: 64, alignment: .leading)
            Slider(value: value, in: range, onEditingChanged: { editing in
                // One movement of the slider is one step for Undo.
                if editing { model.beginPanZoomStroke() } else { model.endPanZoomStroke() }
            })
            .accessibilityLabel(title)
            .accessibilityValue(Text(verbatim: display))
            .accessibilityIdentifier(identifier)
            Text(verbatim: display)
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.subtle)
                .frame(width: 50, alignment: .trailing)
        }
        .frame(minHeight: 40)
    }

    private func presetsAndClipboard(clip: Clip) -> some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(PanZoomPreset.allCases) { preset in
                    Button(preset.title) { model.applyPanZoomPreset(preset) }
                        .accessibilityIdentifier("panZoom.preset.\(preset.rawValue)")
                }
            } label: {
                Label("Ready-made", systemImage: "wand.and.stars")
                    .lineLimit(1)
            }
            .accessibilityIdentifier("panZoom.presets")
            Spacer(minLength: 0)
            Button {
                model.copyPanZoom()
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .accessibilityIdentifier("panZoom.copy")
            Button {
                model.pastePanZoom()
            } label: {
                Label("Paste", systemImage: "doc.on.clipboard")
            }
            .disabled(model.copiedPanZoom == nil)
            .accessibilityIdentifier("panZoom.paste")
        }
        .font(.footnote)
        .buttonStyle(.bordered)
        .tint(Theme.ink)
        .frame(minHeight: 44)
    }

    @ViewBuilder
    private func movement(session: PanZoomSession, clip: Clip, motion: ClipMotion) -> some View {
        let seconds = clip.duration.seconds
        HStack(spacing: 6) {
            Picker("Pace", selection: Binding(
                get: { model.panZoomEasing(of: clip, target: session.target) },
                set: { model.setPanZoomEasing($0) }
            )) {
                ForEach(MotionEasing.allCases) { easing in
                    Text(easing.title).tag(easing)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("panZoom.easing")
            Spacer(minLength: 0)
            Button {
                model.swapPanZoomEnds()
            } label: {
                Label("Swap", systemImage: "arrow.left.arrow.right")
            }
            .accessibilityLabel("Swap the Start and End positions")
            .accessibilityIdentifier("panZoom.swap")
            Button {
                model.reversePanZoom()
            } label: {
                Label("Reverse", systemImage: "arrow.uturn.left")
            }
            .accessibilityLabel("Play the movement backwards")
            .accessibilityIdentifier("panZoom.reverse")
        }
        .font(.footnote)
        .buttonStyle(.bordered)
        .tint(Theme.ink)
        .frame(minHeight: 44)

        sliderRow(
            title: "Begins",
            value: Binding(
                get: { motion.moveStart * 100 },
                set: { model.setPanZoomWindow(start: $0 / 100, end: max(motion.moveEnd, $0 / 100 + 0.01)) }
            ),
            range: 0...99,
            display: String(format: "%.1fs", motion.moveStart * seconds),
            identifier: "panZoom.begins"
        )
        sliderRow(
            title: "Ends",
            value: Binding(
                get: { motion.moveEnd * 100 },
                set: { model.setPanZoomWindow(start: min(motion.moveStart, $0 / 100 - 0.01), end: $0 / 100) }
            ),
            range: 1...100,
            display: String(format: "%.1fs", motion.moveEnd * seconds),
            identifier: "panZoom.ends"
        )
    }

    /// Extra positions between Start and End: the keyframe mode.
    @ViewBuilder
    private func extraPositions(session: PanZoomSession, clip: Clip, motion: ClipMotion) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    model.addPanZoomKeyframe()
                } label: {
                    Label("Add a position at the playhead", systemImage: "plus.diamond")
                        .lineLimit(1)
                }
                .accessibilityIdentifier("panZoom.keyframe.add")
                ForEach(Array(motion.keyframes.enumerated()), id: \.offset) { index, keyframe in
                    Button {
                        model.selectPanZoomTarget(.keyframe(index))
                    } label: {
                        Text(verbatim: "\(index + 1) · \(String(format: "%.1fs", keyframe.position * clip.duration.seconds))")
                            .font(.footnote.monospacedDigit())
                    }
                    .tint(session.target == .keyframe(index) ? Theme.accent : Theme.ink)
                    .accessibilityLabel("Position \(index + 1)")
                    .accessibilityAddTraits(session.target == .keyframe(index) ? .isSelected : [])
                    .accessibilityIdentifier("panZoom.keyframe.\(index)")
                }
            }
            .font(.footnote)
            .buttonStyle(.bordered)
            .tint(Theme.ink)
        }
        .frame(minHeight: 44)

        if case .keyframe(let index) = session.target, motion.keyframes.indices.contains(index) {
            sliderRow(
                title: "Moment",
                value: Binding(
                    get: { motion.keyframes[index].position * 100 },
                    set: { model.setPanZoomKeyframePosition($0 / 100) }
                ),
                range: 0...100,
                display: String(format: "%.1fs", motion.keyframes[index].position * clip.duration.seconds),
                identifier: "panZoom.keyframe.moment"
            )
            HStack(spacing: 6) {
                Button {
                    model.duplicatePanZoomKeyframe()
                } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }
                .accessibilityIdentifier("panZoom.keyframe.duplicate")
                Button(role: .destructive) {
                    model.removePanZoomKeyframe()
                } label: {
                    Label("Remove", systemImage: "trash")
                }
                .accessibilityIdentifier("panZoom.keyframe.remove")
                Spacer(minLength: 0)
            }
            .font(.footnote)
            .buttonStyle(.bordered)
            .tint(Theme.ink)
            .frame(minHeight: 44)
        }
    }
}

/// One position as a small picture of the whole frame, with a rectangle
/// round the part that is on screen there. Tapping it shows that position.
private struct PanZoomThumbnail: View {
    let model: EditorViewModel
    let clip: Clip
    let target: PanZoomTarget
    let isSelected: Bool

    @State private var image: UIImage?

    private var title: String { target == .start ? "Start" : "End" }

    /// The moment of the source file the position shows.
    private var sourceSeconds: Double {
        let frame = MediaTime(ticks: Int64(MediaTime.timescale) / Int64(max(model.project.frameRate, 1)))
        let offset = target == .start ? MediaTime.zero : max(.zero, clip.duration - frame)
        return (clip.sourceStart + clip.sourceOffset(atTimelineOffset: offset)).seconds
    }

    var body: some View {
        let box = model.panZoomBox(target, of: clip)
        let geometry = model.pictureGeometry(for: clip)
        Button {
            model.selectPanZoomTarget(target)
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    Color.black
                    picture(geometry: geometry, box: box)
                }
                .frame(height: 58)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSelected ? Theme.accent : Theme.ink.opacity(0.25), lineWidth: isSelected ? 2.5 : 1)
                }
                Text(verbatim: "\(title) \(box.percent)%")
                    .font(.caption2.monospacedDigit().weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) position")
        .accessibilityValue("Zoom \(box.percent) percent")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(target == .start ? "panZoom.start" : "panZoom.end")
        .task(id: "\(clip.mediaID)|\((sourceSeconds * 4).rounded())") {
            guard let url = model.mediaURL(for: clip) else { return }
            image = await ThumbnailProvider.shared.image(for: url, atSeconds: sourceSeconds, maxDimension: 240)
        }
    }

    /// The whole picture, turned and mirrored as the clip is, and the part
    /// of it this position shows.
    @ViewBuilder
    private func picture(geometry: PictureGeometry?, box: FrameBox) -> some View {
        let aspect = geometry?.pictureAspect ?? 16.0 / 9.0
        let turns = ((clip.framing.quarterTurns % 4) + 4) % 4
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let turned = turns % 2 == 1
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: turned ? height : width, height: turned ? width : height)
                        .scaleEffect(x: clip.framing.isMirrored ? -1 : 1, y: 1)
                        .rotationEffect(.degrees(Double(turns) * 90))
                        .position(x: width / 2, y: height / 2)
                }
                if let geometry {
                    let part = geometry.visiblePart(box)
                    Rectangle()
                        .strokeBorder(Color.white, lineWidth: 1.5)
                        .background(Theme.accent.opacity(0.18))
                        .frame(width: max(part.width * width, 6), height: max(part.height * height, 6))
                        .position(x: part.midX * width, y: part.midY * height)
                }
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
    }
}

/// Lies over the preview while Pan & Zoom is open. Pinching and dragging
/// here change the framing of the clip itself at the position on show, so
/// what is seen is what is exported.
struct PanZoomSurface: View {
    let model: EditorViewModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            PanZoomTouchView(
                onBegin: { model.beginPanZoomGesture() },
                onRebase: { model.rebasePanZoomGesture() },
                onChange: { magnification, focus, shift in
                    model.updatePanZoomGesture(
                        magnification: magnification, focusX: focus.x, focusY: focus.y,
                        dx: shift.width, dy: shift.height
                    )
                },
                onEnd: { model.endPanZoomGesture() },
                onNudge: { magnification, dx, dy in
                    model.nudgePanZoom(magnification: magnification, dx: dx, dy: dy)
                }
            )
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Theme.accent, lineWidth: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Label("Pinch and drag the picture", systemImage: "hand.draw")
                .font(.caption2)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.black.opacity(0.6), in: Capsule())
                .foregroundStyle(.white)
                .padding(8)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Pinch and drag with UIKit's recognisers: they report the middle of the
/// fingers and stay steady when a finger lands or lifts part-way.
private struct PanZoomTouchView: UIViewRepresentable {
    let onBegin: () -> Void
    let onRebase: () -> Void
    /// Magnification since the pinch began, the point it began at and the
    /// shift since then, the last two as fractions of the canvas.
    let onChange: (Double, CGPoint, CGSize) -> Void
    let onEnd: () -> Void
    /// A step for people who do not pinch and drag.
    let onNudge: (Double, Double, Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 2
        pan.delegate = context.coordinator
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        pinch.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        context.coordinator.panRecognizer = pan
        context.coordinator.pinchRecognizer = pinch

        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "panZoom.surface"
        view.accessibilityLabel = "Picture framing"
        view.accessibilityHint = "Pinch to zoom and drag to move the picture, or use the actions."
        let coordinator = context.coordinator
        func action(_ name: String, _ magnification: Double, _ dx: Double, _ dy: Double) -> UIAccessibilityCustomAction {
            UIAccessibilityCustomAction(name: name) { _ in
                coordinator.parent.onNudge(magnification, dx, dy)
                return true
            }
        }
        view.accessibilityCustomActions = [
            action("Zoom in", 1.1, 0, 0),
            action("Zoom out", 1 / 1.1, 0, 0),
            action("Move left", 1, -0.05, 0),
            action("Move right", 1, 0.05, 0),
            action("Move up", 1, 0, -0.05),
            action("Move down", 1, 0, 0.05),
        ]
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: PanZoomTouchView
        weak var panRecognizer: UIPanGestureRecognizer?
        weak var pinchRecognizer: UIPinchGestureRecognizer?
        private var active = 0
        private var scale = 1.0
        private var focus = CGPoint(x: 0.5, y: 0.5)

        init(_ parent: PanZoomTouchView) {
            self.parent = parent
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }

        private func start() {
            if active == 0 {
                scale = 1
                focus = CGPoint(x: 0.5, y: 0.5)
                parent.onBegin()
            }
            active += 1
        }

        private func finish() {
            active = max(active - 1, 0)
            if active == 0 {
                parent.onEnd()
            }
        }

        /// What follows is measured from the framing as it is now.
        private func rebase(in view: UIView) {
            parent.onRebase()
            panRecognizer?.setTranslation(.zero, in: view)
            scale = 1
        }

        private func report(in view: UIView) {
            let size = view.bounds.size
            guard size.width > 0, size.height > 0 else { return }
            let moved = panRecognizer?.translation(in: view) ?? .zero
            parent.onChange(scale, focus, CGSize(width: moved.x / size.width, height: moved.y / size.height))
        }

        @objc func pan(_ recognizer: UIPanGestureRecognizer) {
            guard let view = recognizer.view else { return }
            switch recognizer.state {
            case .began:
                start()
                recognizer.setTranslation(.zero, in: view)
            case .changed:
                report(in: view)
            case .ended, .cancelled, .failed:
                report(in: view)
                if active > 1 {
                    // A pinch carries on: measure it from the framing as
                    // it is now, since the drag no longer reports.
                    rebase(in: view)
                    pinchRecognizer?.scale = 1
                }
                finish()
            default:
                break
            }
        }

        @objc func pinch(_ recognizer: UIPinchGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let size = view.bounds.size
            switch recognizer.state {
            case .began:
                start()
                rebase(in: view)
                let point = recognizer.location(in: view)
                if size.width > 0, size.height > 0 {
                    focus = CGPoint(x: point.x / size.width, y: point.y / size.height)
                }
                scale = Double(recognizer.scale)
                report(in: view)
            case .changed:
                scale = Double(recognizer.scale)
                report(in: view)
            case .ended, .cancelled, .failed:
                // A finger may stay down and carry on dragging.
                rebase(in: view)
                finish()
            default:
                break
            }
        }
    }
}
