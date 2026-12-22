import SwiftUI

/// The times along the top of the timeline. Only the part on screen is
/// drawn, so a long project costs no more than a short one.
struct TimelineRulerView: View {
    /// How far the timeline has been scrolled, in points.
    let offset: CGFloat
    let pixelsPerSecond: CGFloat
    let duration: Double

    var body: some View {
        Canvas { context, size in
            let side = size.width / 2
            let pps = Double(max(pixelsPerSecond, 1))
            let marks = TimelineRuler.marks(
                from: Double(offset - side) / pps,
                to: Double(offset + side) / pps,
                duration: duration,
                pixelsPerSecond: pps
            )
            for mark in marks {
                let x = side + CGFloat(mark.seconds * pps) - offset
                let labelled = mark.label != nil
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height))
                line.addLine(to: CGPoint(x: x, y: size.height - (labelled ? 7 : 4)))
                context.stroke(line, with: .color(.white.opacity(labelled ? 0.7 : 0.35)), lineWidth: 1)
                if let label = mark.label {
                    let text = Text(verbatim: label)
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                        .foregroundColor(Color.white.opacity(0.78))
                    context.draw(text, at: CGPoint(x: x + 3, y: 0), anchor: .topLeading)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Time ruler")
        .accessibilityValue(Text(verbatim: spokenStep))
        .accessibilityIdentifier("editor.ruler")
    }

    private var spokenStep: String {
        let step = TimelineRuler.labelStep(pixelsPerSecond: Double(max(pixelsPerSecond, 1)))
        if step < 1 { return "A mark every half second" }
        if step < 60 { return "A mark every \(Int(step)) seconds" }
        return "A mark every \(Int(step / 60)) minutes"
    }
}

/// Loudness drawn as bars.
private struct WaveformShape: Shape {
    let bars: [Float]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !bars.isEmpty, rect.width > 0 else { return path }
        let step = rect.width / CGFloat(bars.count)
        let barWidth = max(step * 0.6, 1)
        for (index, value) in bars.enumerated() {
            let barHeight = max(CGFloat(value) * rect.height, 1)
            path.addRect(CGRect(
                x: rect.minX + CGFloat(index) * step + (step - barWidth) / 2,
                y: rect.midY - barHeight / 2,
                width: barWidth,
                height: barHeight
            ))
        }
        return path
    }
}

/// The sound of one stretch of a file, as bars across a clip. Nothing is
/// drawn until the file has been measured, or when it has no sound.
struct WaveformStrip: View {
    let url: URL
    let mediaDuration: MediaTime
    /// Where in the file the clip begins, and how much of the file it plays.
    let sourceStart: Double
    let sourceDuration: Double
    let width: CGFloat
    let height: CGFloat

    @State private var peaks: [Float] = []

    var body: some View {
        ZStack {
            if !peaks.isEmpty {
                // At most 600 bars, however far the timeline is zoomed in.
                WaveformShape(bars: Waveform.bars(
                    from: peaks,
                    sourceStart: sourceStart,
                    sourceDuration: sourceDuration,
                    count: max(1, min(600, Int(width / 3)))
                ))
                .fill(Color.white.opacity(0.55))
            }
        }
        .frame(width: max(width, 1), height: max(height, 1))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) {
            peaks = await WaveformProvider.shared.peaks(for: url, duration: mediaDuration)
        }
    }
}

/// The button on the join between two clips. Tapping it opens the
/// transition for that join.
struct JoinButton: View {
    let transition: ClipTransition?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: transition == nil ? "plus.square.fill" : "arrow.left.arrow.right.square.fill")
                .font(.system(size: 17))
                .foregroundStyle(.white, transition == nil ? Color.black.opacity(0.6) : Theme.accentStrong)
                .frame(width: 28, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(transition.map { "Transition: \($0.kind.title)" } ?? "Add a transition")
        .accessibilityHint("Opens the transition between these two clips")
        .accessibilityIdentifier("editor.join")
    }
}

/// Which join the transition sheet is open for: the clip after it.
struct JoinTarget: Identifiable {
    let id: UUID
}

/// Chooses how one clip takes over from the clip before it. Changes show in
/// the preview at once and are one undo step.
struct TransitionSheet: View {
    let model: EditorViewModel
    let clipID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var kind: TransitionKind?
    @State private var seconds: Double

    init(model: EditorViewModel, clipID: UUID) {
        self.model = model
        self.clipID = clipID
        let current = model.project.timeline.clips.first { $0.id == clipID }?.transitionIn
        _kind = State(initialValue: current?.kind)
        _seconds = State(initialValue: current?.duration.seconds ?? ClipTransition.defaultDuration.seconds)
    }

    private var transition: ClipTransition? {
        kind.map { ClipTransition(kind: $0, duration: MediaTime(seconds: seconds)) }
    }

    private var joinCount: Int {
        max(model.project.timeline.clips.count - 1, 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                        choice(nil)
                        ForEach(TransitionKind.allCases) { option in
                            choice(option)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if kind != nil {
                    Section {
                        LabeledSlider(
                            title: "Length",
                            value: $seconds,
                            range: ClipTransition.durationRange,
                            display: String(format: "%.1fs", seconds),
                            identifier: "transition.duration"
                        )
                    } footer: {
                        Text("Both clips play at once during a transition, so the video gets shorter by its length. A transition is never longer than half of either clip.")
                    }
                }
                if joinCount > 1 {
                    Section {
                        Button(kind == nil ? "Remove from every join" : "Use on every join") {
                            model.setTransitionOnEveryJoin(transition)
                            dismiss()
                        }
                        .accessibilityIdentifier("transition.applyAll")
                    } footer: {
                        Text("This video has \(joinCount) joins between clips.")
                    }
                }
            }
            .navigationTitle("Transition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("transition.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(Theme.accent)
        .onAppear {
            model.showJoin(beforeClip: clipID)
            model.beginInteractiveEdit()
        }
        .onChange(of: kind) { _, _ in
            model.updateTransitionDraft(clipID: clipID, transition: transition)
        }
        .onChange(of: seconds) { _, _ in
            model.updateTransitionDraft(clipID: clipID, transition: transition)
        }
        .onDisappear {
            model.endInteractiveEdit()
        }
    }

    private func choice(_ option: TransitionKind?) -> some View {
        let chosen = kind == option
        return Button {
            kind = option
        } label: {
            VStack(spacing: 5) {
                Image(systemName: Self.symbol(for: option))
                    .font(.title3)
                Text(option?.title ?? "None")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .padding(.horizontal, 4)
            .background(
                chosen ? Theme.accent.opacity(0.22) : Color.secondary.opacity(0.12),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(chosen ? Theme.accent : Color.clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
        }
        // Without this every button in the row answers one tap.
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("transition.kind.\(option?.rawValue ?? "none")")
    }

    private static func symbol(for kind: TransitionKind?) -> String {
        switch kind {
        case nil: return "nosign"
        case .crossfade?: return "circle.lefthalf.filled"
        case .fadeBlack?: return "moon.fill"
        case .fadeWhite?: return "sun.max.fill"
        case .slide?: return "arrow.right.square"
        case .wipe?: return "rectangle.split.2x1"
        case .zoom?: return "plus.magnifyingglass"
        }
    }
}

/// The button at the left end of a row. Its picture says what is switched
/// on; tapping it offers lock, mute and hide for that row.
struct RowHeader: View {
    let row: TimelineRow
    let state: RowState
    /// Whether anything on the row makes sound.
    let hasSound: Bool
    let canHide: Bool
    /// The whole button, so all of it can be tapped.
    let size: CGSize
    let onLock: (Bool) -> Void
    let onMute: (Bool) -> Void
    let onHide: (Bool) -> Void

    private var symbol: String {
        if state.isLocked { return "lock.fill" }
        if state.isHidden { return "eye.slash.fill" }
        if state.isMuted { return "speaker.slash.fill" }
        switch row {
        case .overlay: return "square.stack"
        case .main: return "film"
        case .audio: return "music.note"
        }
    }

    private var spokenState: String {
        var parts: [String] = []
        if state.isLocked { parts.append("locked") }
        if state.isHidden { parts.append("hidden") }
        if state.isMuted { parts.append("muted") }
        return parts.isEmpty ? "nothing switched on" : parts.joined(separator: ", ")
    }

    var body: some View {
        Menu {
            Button {
                onLock(!state.isLocked)
            } label: {
                Label(state.isLocked ? "Unlock row" : "Lock row", systemImage: state.isLocked ? "lock.open" : "lock")
            }
            if hasSound {
                Button {
                    onMute(!state.isMuted)
                } label: {
                    Label(
                        state.isMuted ? "Unmute row" : "Mute row",
                        systemImage: state.isMuted ? "speaker.wave.2" : "speaker.slash"
                    )
                }
            }
            if canHide {
                Button {
                    onHide(!state.isHidden)
                } label: {
                    Label(state.isHidden ? "Show row" : "Hide row", systemImage: state.isHidden ? "eye" : "eye.slash")
                }
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(state.isDefault ? Color.white.opacity(0.6) : Theme.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // More than one thing switched on: a dot says the picture is not the whole story.
                if [state.isLocked, state.isHidden, state.isMuted].filter({ $0 }).count > 1 {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 4, height: 4)
                        .padding(3)
                }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
        }
        // Said in one piece: a menu button does not always pass on a value.
        .accessibilityLabel("\(row.title), \(spokenState)")
        .accessibilityIdentifier("editor.row.\(row.key)")
    }
}
