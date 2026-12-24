import SwiftUI

/// Sits exactly over the preview picture. Each title or photo showing at the
/// playhead gets an invisible touch area in the same place the renderer draws
/// it: tap to select, then drag to move and pinch to resize.
struct OverlayCanvas: View {
    let model: EditorViewModel
    let size: CGSize

    var body: some View {
        ZStack {
            ForEach(model.visibleOverlays) { overlay in
                let frame = model.overlayFrame(overlay, in: size)
                let isSelected = model.selection == .overlay(overlay.id)
                Rectangle()
                    .fill(Color.white.opacity(0.001))
                    .frame(width: max(frame.width, 24), height: max(frame.height, 24))
                    .overlay {
                        if isSelected {
                            Rectangle()
                                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.selection = isSelected ? nil : .overlay(overlay.id)
                    }
                    .gesture(
                        SimultaneousGesture(
                            DragGesture(minimumDistance: 2, coordinateSpace: .global),
                            MagnifyGesture()
                        )
                        .onChanged { value in
                            guard size.width > 0, size.height > 0 else { return }
                            model.beginInteractiveEdit()
                            let translation = value.first?.translation ?? .zero
                            let magnification = value.second?.magnification ?? 1
                            model.updateOverlayGeometry(
                                id: overlay.id,
                                dx: Double(translation.width / size.width),
                                dy: Double(translation.height / size.height),
                                scale: Double(magnification)
                            )
                        }
                        .onEnded { _ in
                            model.endInteractiveEdit()
                        },
                        including: isSelected ? .all : .subviews
                    )
                    .rotationEffect(.degrees(overlay.rotationDegrees))
                    .position(x: frame.midX, y: frame.midY)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(overlay.kindName) on the video: \(model.title(for: overlay))")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier("editor.preview.overlay")
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// Editor for one title or photo. Changes show in the preview as they are
/// made; everything done while the sheet is open is one undo step.
struct OverlayEditorSheet: View {
    let model: EditorViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Overlay
    @FocusState private var textFocused: Bool

    init(model: EditorViewModel, overlay: Overlay) {
        self.model = model
        // An animated overlay is edited as it looks at the playhead.
        _draft = State(initialValue: overlay.resolved(at: model.localTime(in: overlay)))
    }

    private var style: Binding<TextStyle> {
        Binding(
            get: {
                if case .text(let style) = draft.content { return style }
                return TextStyle(text: "")
            },
            set: { draft.content = .text($0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.isText {
                    Section("Text") {
                        TextField("Type here", text: style.text, axis: .vertical)
                            .lineLimit(1...4)
                            .focused($textFocused)
                            .accessibilityIdentifier("overlay.text.field")
                        swatches
                    }
                    Section("Lettering") {
                        Picker("Typeface", selection: style.face) {
                            ForEach(TextFace.allCases) { face in
                                Text(face.title).tag(face)
                            }
                        }
                        .accessibilityIdentifier("overlay.text.face")
                        Toggle("Bold", isOn: style.isBold)
                        Toggle("Slanted", isOn: style.isItalic)
                            .accessibilityIdentifier("overlay.text.italic")
                        Picker("Lines of text", selection: style.alignment) {
                            ForEach(TextAlignmentChoice.allCases) { choice in
                                Text(choice.title).tag(choice)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("overlay.text.alignment")
                        LabeledSlider(
                            title: "Outline",
                            value: style.outline,
                            range: TextStyle.outlineRange,
                            display: "\(Int((style.wrappedValue.outline * 100).rounded()))%",
                            identifier: "overlay.text.outline"
                        )
                        LabeledSlider(
                            title: "Letters",
                            value: style.letterSpacing,
                            range: TextStyle.letterSpacingRange,
                            display: "\(Int((style.wrappedValue.letterSpacing * 100).rounded()))%",
                            identifier: "overlay.text.letterSpacing"
                        )
                        LabeledSlider(
                            title: "Lines",
                            value: style.lineSpacing,
                            range: TextStyle.lineSpacingRange,
                            display: "\(Int((style.wrappedValue.lineSpacing * 100).rounded()))%",
                            identifier: "overlay.text.lineSpacing"
                        )
                        Toggle("Dark box behind the text", isOn: style.hasBackground)
                        Toggle("Shadow", isOn: style.hasShadow)
                    }
                }
                Section(draft.isText ? "Size and angle" : draft.kindName) {
                    LabeledSlider(
                        title: "Size",
                        value: $draft.size,
                        range: draft.sizeRange,
                        display: "\(Int((draft.size * 100).rounded()))%",
                        identifier: "overlay.size"
                    )
                    LabeledSlider(
                        title: "Angle",
                        value: $draft.rotationDegrees,
                        range: -180...180,
                        display: "\(Int(draft.rotationDegrees.rounded()))°",
                        identifier: "overlay.angle"
                    )
                    LabeledSlider(
                        title: "Opacity",
                        value: $draft.opacity,
                        range: 0.1...1,
                        display: "\(Int((draft.opacity * 100).rounded()))%",
                        identifier: "overlay.opacity"
                    )
                    Button("Move to the centre") {
                        draft.centerX = 0.5
                        draft.centerY = 0.5
                    }
                    .accessibilityIdentifier("overlay.centre")
                    if draft.isAnimated {
                        Text("This item is animated. Changes to its place, size, angle and opacity are saved as a keyframe where the playhead is.")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtle)
                    }
                }
                if draft.isVideo {
                    Section("Sound") {
                        LabeledSlider(
                            title: "Volume",
                            value: $draft.volume,
                            range: 0...2,
                            display: "\(Int((draft.volume * 100).rounded()))%",
                            identifier: "overlay.volume"
                        )
                        Toggle("Mute", isOn: $draft.isMuted)
                            .accessibilityIdentifier("overlay.mute")
                    }
                }
                Section {
                    Toggle("Behind the video", isOn: $draft.isBehindVideo)
                        .accessibilityIdentifier("overlay.behind")
                    if !draft.isText {
                        GreenScreenControls(key: $draft.chromaKey, identifier: "overlay.greenScreen")
                    }
                } header: {
                    Text("Layer")
                } footer: {
                    Text("Behind the video, it shows where the video leaves the canvas empty and through a clip whose background colour was removed.")
                }
            }
            .navigationTitle(draft.kindName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("overlay.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(Theme.accent)
        .onAppear {
            model.beginInteractiveEdit()
            if case .text(let style) = draft.content, style.text == "Your text" {
                textFocused = true
            }
        }
        .onChange(of: draft) { _, newValue in
            model.updateOverlayDraft(newValue)
        }
        .onDisappear {
            model.endInteractiveEdit()
        }
    }

    private var swatches: some View {
        HStack(spacing: 10) {
            ForEach(Array(RGBAColor.palette.enumerated()), id: \.offset) { index, color in
                let isChosen = style.wrappedValue.color == color
                Button {
                    style.wrappedValue.color = color
                } label: {
                    Circle()
                        .fill(Color(red: color.red, green: color.green, blue: color.blue))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Circle().strokeBorder(
                                isChosen ? Theme.accent : Color.gray.opacity(0.6),
                                lineWidth: isChosen ? 3 : 1
                            )
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Text colour \(index + 1)")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// A slider with its name on the left and its value on the right.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let display: String
    let identifier: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)
                .frame(width: 82, alignment: .leading)
            Slider(value: $value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(Text(verbatim: display))
                .accessibilityIdentifier(identifier)
            Text(verbatim: display)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.subtle)
                .frame(width: 52, alignment: .trailing)
        }
    }
}

/// Controls for making one colour see-through, shared by clips and photos.
struct GreenScreenControls: View {
    @Binding var key: ChromaKey?
    let identifier: String

    private var isOn: Binding<Bool> {
        Binding(get: { key != nil }, set: { key = $0 ? (key ?? ChromaKey()) : nil })
    }

    private var isBlue: Binding<Bool> {
        Binding(
            get: { abs((key?.hue ?? ChromaKey.greenHue) - ChromaKey.blueHue) < 0.01 },
            set: { key?.hue = $0 ? ChromaKey.blueHue : ChromaKey.greenHue }
        )
    }

    private var tolerance: Binding<Double> {
        Binding(get: { key?.tolerance ?? ChromaKey().tolerance }, set: { key?.tolerance = $0 })
    }

    var body: some View {
        Toggle("Remove a background colour", isOn: isOn)
            .accessibilityIdentifier("\(identifier).on")
        if key != nil {
            Picker("Colour to remove", selection: isBlue) {
                Text("Green").tag(false)
                Text("Blue").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("\(identifier).colour")
            LabeledSlider(
                title: "Strength",
                value: tolerance,
                range: ChromaKey.toleranceRange,
                display: "\(Int((tolerance.wrappedValue * 400).rounded()))",
                identifier: "\(identifier).strength"
            )
        }
    }
}
