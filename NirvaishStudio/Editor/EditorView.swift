import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Loads a project from disk, then shows the editor for it.
struct EditorScreen: View {
    let projectID: UUID

    @Environment(ProjectStore.self) private var store
    @State private var model: EditorViewModel?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let model {
                EditorView(model: model)
            } else if let loadError {
                ContentUnavailableView(
                    "This project cannot be opened",
                    systemImage: "exclamationmark.triangle",
                    description: Text(loadError)
                )
            } else {
                ProgressView()
            }
        }
        .task {
            guard model == nil, loadError == nil else { return }
            do {
                model = EditorViewModel(project: try store.load(id: projectID), store: store)
            } catch {
                loadError = error.localizedDescription
            }
        }
    }
}

struct EditorView: View {
    let model: EditorViewModel

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPhotoPicker = false
    @State private var showFilePicker = false
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var showExport = false

    private var hasClips: Bool { !model.project.timeline.clips.isEmpty }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                // Landscape phone: preview on the left, controls on the right.
                HStack(spacing: 0) {
                    preview
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) {
                        transport
                        TimelineStrip(model: model)
                        inspector
                        tools
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    preview
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    transport
                    TimelineStrip(model: model)
                    inspector
                    tools
                }
            }
        }
        .background(Theme.editorBackground.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .navigationTitle(model.project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.editorBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Export") {
                    model.pause()
                    showExport = true
                }
                .fontWeight(.semibold)
                .disabled(!hasClips)
                .accessibilityIdentifier("editor.export")
            }
        }
        .overlay {
            if model.isImporting {
                importingOverlay
            }
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $pickedItems,
            maxSelectionCount: 10,
            matching: .videos,
            preferredItemEncoding: .current
        )
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            pickedItems = []
            Task { await model.importPicked(items) }
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.movie],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task { await model.importFiles(urls) }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(project: model.project, mediaDirectory: model.mediaDirectory)
        }
        .alert("Please note", isPresented: errorBinding) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onAppear { model.activate() }
        .onDisappear { model.teardown() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.pause()
                model.saveNow()
            }
        }
    }

    // MARK: Preview

    private var preview: some View {
        ZStack {
            Color.black
            if hasClips {
                PlayerLayerView(player: model.player)
                if let problem = model.previewError {
                    Text(problem)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding()
                        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                        .padding()
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "video.badge.plus")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Add a video to begin")
                        .foregroundStyle(.secondary)
                    addMenu {
                        Label("Add video", systemImage: "plus")
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("editor.empty.add")
                }
                .padding()
            }
        }
        .aspectRatio(model.project.canvas.aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .padding(10)
    }

    // MARK: Transport

    private var transport: some View {
        HStack(spacing: 18) {
            Text("\(model.playhead.timecode) / \(model.duration.timecode)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Position \(model.playhead.shortLabel) of \(model.duration.shortLabel)")
                .accessibilityIdentifier("editor.timecode")
            Spacer()
            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!model.canUndo)
            .accessibilityLabel("Undo")
            .accessibilityIdentifier("editor.undo")
            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!model.canRedo)
            .accessibilityLabel("Redo")
            .accessibilityIdentifier("editor.redo")
            Button {
                model.togglePlayback()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .disabled(!hasClips)
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("editor.playPause")
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .tint(.white)
    }

    // MARK: Inspector for the selected clip

    @ViewBuilder
    private var inspector: some View {
        if let clip = model.selectedClip {
            ClipVolumeRow(clip: clip, model: model)
                .id(clip.id)
        } else if hasClips {
            Text("Tap a clip to select it. Drag its yellow edges to trim. Pinch the timeline to zoom.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    // MARK: Tools

    private var tools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                addMenu {
                    ToolLabel(title: "Add", systemImage: "plus.rectangle.on.rectangle")
                }
                .accessibilityIdentifier("editor.tool.add")

                ToolButton(title: "Split", systemImage: "scissors", identifier: "editor.tool.split", disabled: !hasClips) {
                    model.splitAtPlayhead()
                }
                ToolButton(title: "Duplicate", systemImage: "plus.square.on.square", identifier: "editor.tool.duplicate", disabled: model.selectedClip == nil) {
                    model.duplicateSelected()
                }
                ToolButton(title: "Earlier", systemImage: "arrow.left.to.line", identifier: "editor.tool.moveEarlier", disabled: !model.canMoveSelected(by: -1)) {
                    model.moveSelected(by: -1)
                }
                ToolButton(title: "Later", systemImage: "arrow.right.to.line", identifier: "editor.tool.moveLater", disabled: !model.canMoveSelected(by: 1)) {
                    model.moveSelected(by: 1)
                }
                ToolButton(title: "Delete", systemImage: "trash", identifier: "editor.tool.delete", disabled: model.selectedClip == nil) {
                    model.deleteSelected()
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(height: 64)
        .background(Theme.editorBackground)
    }

    private func addMenu<LabelView: View>(@ViewBuilder label: () -> LabelView) -> some View {
        Menu {
            Button {
                model.pause()
                showPhotoPicker = true
            } label: {
                Label("From Photos", systemImage: "photo.on.rectangle")
            }
            Button {
                model.pause()
                showFilePicker = true
            } label: {
                Label("From Files", systemImage: "folder")
            }
        } label: {
            label()
        }
        .disabled(model.isImporting)
    }

    private var importingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text(model.importStatus)
                    .font(.footnote)
            }
            .padding(24)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
        }
        .accessibilityIdentifier("editor.importing")
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }
}

/// Volume slider and mute button for one clip. The edit is committed when the
/// finger lifts, so one drag is one undo step.
private struct ClipVolumeRow: View {
    let clip: Clip
    let model: EditorViewModel

    @State private var volume: Double

    init(clip: Clip, model: EditorViewModel) {
        self.clip = clip
        self.model = model
        _volume = State(initialValue: clip.volume)
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.setMuted(!clip.isMuted, forClip: clip.id)
            } label: {
                Image(systemName: clip.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(clip.isMuted ? "Unmute clip" : "Mute clip")
            .accessibilityIdentifier("editor.clip.mute")

            Slider(value: $volume, in: 0...2) { editing in
                if !editing {
                    model.setVolume(volume, forClip: clip.id)
                }
            }
            .disabled(clip.isMuted)
            .accessibilityLabel("Clip volume")
            .accessibilityValue("\(Int((volume * 100).rounded())) percent")
            .accessibilityIdentifier("editor.clip.volume")

            Text("\(Int((volume * 100).rounded()))%")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .tint(Theme.accent)
        .onChange(of: clip.volume) { _, newValue in
            // Keeps the slider right after Undo or Redo.
            volume = newValue
        }
    }
}

private struct ToolLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 20))
                .frame(height: 24)
            Text(title)
                .font(.caption2)
        }
        .frame(minWidth: 60, minHeight: 52)
        .contentShape(Rectangle())
    }
}

private struct ToolButton: View {
    let title: String
    let systemImage: String
    let identifier: String
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ToolLabel(title: title, systemImage: systemImage)
        }
        .disabled(disabled)
        .tint(.white)
        .accessibilityIdentifier(identifier)
    }
}
