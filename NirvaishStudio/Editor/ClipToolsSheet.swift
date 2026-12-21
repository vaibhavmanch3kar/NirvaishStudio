import SwiftUI

/// Speed, framing, colour and transition of one clip. Changes show in the
/// preview as they are made; everything done while the sheet is open is one
/// undo step.
struct ClipToolsSheet: View {
    let model: EditorViewModel
    let canHaveTransition: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Clip

    init(model: EditorViewModel, clip: Clip) {
        self.model = model
        self.canHaveTransition = model.canHaveTransition(clip)
        _draft = State(initialValue: clip)
    }

    /// The clip as it now is on the timeline (its length follows its speed).
    private var current: Clip? {
        model.project.timeline.clips.first { $0.id == draft.id }
    }

    private var transitionKind: Binding<TransitionKind?> {
        Binding(
            get: { draft.transitionIn?.kind },
            set: { kind in
                if let kind {
                    draft.transitionIn = ClipTransition(
                        kind: kind,
                        duration: draft.transitionIn?.duration ?? ClipTransition.defaultDuration
                    )
                } else {
                    draft.transitionIn = nil
                }
            }
        )
    }

    private var transitionSeconds: Binding<Double> {
        Binding(
            get: { draft.transitionIn?.duration.seconds ?? ClipTransition.defaultDuration.seconds },
            set: { draft.transitionIn?.duration = MediaTime(seconds: $0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                speedSection
                framingSection
                motionSection
                lookSection
                greenScreenSection
                if canHaveTransition {
                    transitionSection
                }
            }
            .navigationTitle("Adjust clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("clipTools.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(Theme.accent)
        .onAppear {
            model.beginInteractiveEdit()
        }
        .onChange(of: draft) { _, newValue in
            model.updateClipDraft(newValue)
        }
        .onDisappear {
            model.endInteractiveEdit()
        }
    }

    // MARK: Speed

    private var speedSection: some View {
        Section {
            LabeledSlider(
                title: "Speed",
                value: $draft.speed,
                range: Clip.speedRange,
                display: String(format: "%.2fx", draft.speed),
                identifier: "clipTools.speed"
            )
            HStack {
                ForEach([0.25, 0.5, 1.0, 2.0, 4.0], id: \.self) { value in
                    Button(value == 1 ? "Normal" : String(format: "%gx", value)) {
                        draft.speed = value
                    }
                    .buttonStyle(.bordered)
                    .font(.footnote)
                    .accessibilityLabel(value == 1 ? "Normal speed" : String(format: "%g times speed", value))
                    .accessibilityIdentifier("clipTools.speed.\(value)")
                }
            }
        } header: {
            Text("Speed")
        } footer: {
            if let current {
                Text("The clip now lasts \(current.duration.shortLabel). Its sound keeps its natural pitch.")
            }
        }
    }

    // MARK: Framing

    private var framingSection: some View {
        Section {
            Picker("Fit", selection: $draft.framing.mode) {
                ForEach(ClipFraming.Mode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("clipTools.framing.mode")
            LabeledSlider(
                title: "Zoom",
                value: $draft.framing.zoom,
                range: ClipFraming.zoomRange,
                display: String(format: "%.1fx", draft.framing.zoom),
                identifier: "clipTools.framing.zoom"
            )
            LabeledSlider(
                title: "Across",
                value: $draft.framing.offsetX,
                range: ClipFraming.offsetRange,
                display: "\(Int((draft.framing.offsetX * 100).rounded()))%",
                identifier: "clipTools.framing.offsetX"
            )
            LabeledSlider(
                title: "Down",
                value: $draft.framing.offsetY,
                range: ClipFraming.offsetRange,
                display: "\(Int((draft.framing.offsetY * 100).rounded()))%",
                identifier: "clipTools.framing.offsetY"
            )
            Button {
                draft.framing.quarterTurns = (draft.framing.quarterTurns + 1) % 4
            } label: {
                Label("Turn a quarter clockwise", systemImage: "rotate.right")
            }
            .accessibilityIdentifier("clipTools.framing.rotate")
            Toggle("Mirror", isOn: $draft.framing.isMirrored)
                .accessibilityIdentifier("clipTools.framing.mirror")
            if !draft.framing.isDefault {
                Button("Reset framing") {
                    draft.framing = ClipFraming()
                }
                .accessibilityIdentifier("clipTools.framing.reset")
            }
        } header: {
            Text("Framing")
        } footer: {
            Text("Fit shows the whole picture with black bars where needed. Fill covers the canvas and crops what does not fit.")
        }
    }

    // MARK: Slow move and green screen

    private var hasMotion: Binding<Bool> {
        Binding(
            get: { draft.motion != nil },
            set: { on in
                if on {
                    // Starts as a gentle push in from the current framing.
                    draft.motion = draft.motion ?? ClipMotion(
                        endZoom: min(draft.framing.zoom * 1.3, ClipFraming.zoomRange.upperBound),
                        endOffsetX: draft.framing.offsetX,
                        endOffsetY: draft.framing.offsetY
                    )
                } else {
                    draft.motion = nil
                }
            }
        )
    }

    private func motionValue(_ path: WritableKeyPath<ClipMotion, Double>) -> Binding<Double> {
        Binding(
            get: { (draft.motion ?? ClipMotion())[keyPath: path] },
            set: { draft.motion?[keyPath: path] = $0 }
        )
    }

    private var motionSection: some View {
        Section {
            Toggle("Move slowly during the clip", isOn: hasMotion)
                .accessibilityIdentifier("clipTools.motion.on")
            if draft.motion != nil {
                LabeledSlider(
                    title: "End zoom", value: motionValue(\.endZoom), range: ClipFraming.zoomRange,
                    display: String(format: "%.1fx", draft.motion?.endZoom ?? 1),
                    identifier: "clipTools.motion.zoom"
                )
                LabeledSlider(
                    title: "End across", value: motionValue(\.endOffsetX), range: ClipFraming.offsetRange,
                    display: "\(Int(((draft.motion?.endOffsetX ?? 0) * 100).rounded()))%",
                    identifier: "clipTools.motion.offsetX"
                )
                LabeledSlider(
                    title: "End down", value: motionValue(\.endOffsetY), range: ClipFraming.offsetRange,
                    display: "\(Int(((draft.motion?.endOffsetY ?? 0) * 100).rounded()))%",
                    identifier: "clipTools.motion.offsetY"
                )
            }
        } header: {
            Text("Slow move")
        } footer: {
            Text("The picture glides from the framing above to these values by the end of the clip. It suits still shots.")
        }
    }

    private var greenScreenSection: some View {
        Section {
            GreenScreenControls(key: $draft.chromaKey, identifier: "clipTools.greenScreen")
        } header: {
            Text("Green screen")
        } footer: {
            Text("The chosen colour becomes see-through. To put a picture there, add a photo and switch on Behind the video in its editor.")
        }
    }

    // MARK: Look

    private var lookSection: some View {
        Section("Colour") {
            Picker("Filter", selection: $draft.look.filter) {
                ForEach(FilterPreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .accessibilityIdentifier("clipTools.look.filter")
            LabeledSlider(
                title: "Brightness", value: $draft.look.brightness, range: -0.5...0.5,
                display: signed(draft.look.brightness * 200), identifier: "clipTools.look.brightness"
            )
            LabeledSlider(
                title: "Contrast", value: $draft.look.contrast, range: 0.5...1.5,
                display: signed((draft.look.contrast - 1) * 200), identifier: "clipTools.look.contrast"
            )
            LabeledSlider(
                title: "Saturation", value: $draft.look.saturation, range: 0...2,
                display: signed((draft.look.saturation - 1) * 100), identifier: "clipTools.look.saturation"
            )
            LabeledSlider(
                title: "Exposure", value: $draft.look.exposure, range: -2...2,
                display: signed(draft.look.exposure * 50), identifier: "clipTools.look.exposure"
            )
            LabeledSlider(
                title: "Warmth", value: $draft.look.temperature, range: -1...1,
                display: signed(draft.look.temperature * 100), identifier: "clipTools.look.temperature"
            )
            LabeledSlider(
                title: "Sharpness", value: $draft.look.sharpness, range: 0...1,
                display: "\(Int((draft.look.sharpness * 100).rounded()))", identifier: "clipTools.look.sharpness"
            )
            LabeledSlider(
                title: "Vignette", value: $draft.look.vignette, range: 0...1,
                display: "\(Int((draft.look.vignette * 100).rounded()))", identifier: "clipTools.look.vignette"
            )
            if !draft.look.isDefault {
                Button("Reset colour") {
                    draft.look = ClipLook()
                }
                .accessibilityIdentifier("clipTools.look.reset")
            }
        }
    }

    private func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return rounded > 0 ? "+\(rounded)" : "\(rounded)"
    }

    // MARK: Transition

    private var transitionSection: some View {
        Section {
            Picker("Transition", selection: transitionKind) {
                Text("None").tag(TransitionKind?.none)
                ForEach(TransitionKind.allCases) { kind in
                    Text(kind.title).tag(TransitionKind?.some(kind))
                }
            }
            .accessibilityIdentifier("clipTools.transition.kind")
            if draft.transitionIn != nil {
                LabeledSlider(
                    title: "Length",
                    value: transitionSeconds,
                    range: ClipTransition.durationRange,
                    display: String(format: "%.1fs", transitionSeconds.wrappedValue),
                    identifier: "clipTools.transition.duration"
                )
            }
        } header: {
            Text("Transition from the clip before")
        } footer: {
            Text("Both clips play at once during a transition, so the video gets shorter by its length. A transition is never longer than half of either clip.")
        }
    }
}

/// Guide lines over the preview showing the area apps leave uncovered.
struct SafeGuideOverlay: View {
    let guide: SafeGuide

    var body: some View {
        GeometryReader { geometry in
            let insets = guide.insets
            let width = geometry.size.width
            let height = geometry.size.height
            Rectangle()
                .strokeBorder(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .frame(
                    width: max(width * (1 - insets.left - insets.right), 1),
                    height: max(height * (1 - insets.top - insets.bottom), 1)
                )
                .position(
                    x: width * (insets.left + (1 - insets.left - insets.right) / 2),
                    y: height * (insets.top + (1 - insets.top - insets.bottom) / 2)
                )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
