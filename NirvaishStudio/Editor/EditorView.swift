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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    /// The landscape workspace: whether the tool panel is shown, and whether
    /// the preview has the whole screen.
    @State private var showPanel = true
    @State private var previewOnly = false
    @State private var showPhotoPicker = false
    @State private var showFilePicker = false
    @State private var photoPickerKind = ImportKind.video
    @State private var filePickerKind = ImportKind.video
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var showExport = false
    @State private var showDoctor = false
    @State private var editingOverlay: Overlay?
    @State private var editingClip: Clip?
    @State private var editingJoin: JoinTarget?
    @State private var showCaptions = false

    private var hasClips: Bool { model.hasClips }

    private var fileTypes: [UTType] {
        switch filePickerKind {
        case .video, .videoOnTop: return [.movie]
        case .image, .photoClip: return [.image]
        case .audio: return [.audio]
        }
    }

    var body: some View {
        Group {
            if usesWorkspace {
                workspace
            } else if verticalSizeClass == .compact {
                // Landscape phone: preview on the left, controls on the right.
                // There is no height for two rows of tools on one side, so
                // the tools for the selected item sit under the preview.
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        preview
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        if model.panZoom == nil {
                            fittedToolRow(identifier: "editor.tools.selection") { selectionTools }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 0) {
                        transport
                        TimelineStrip(model: model, onJoinTap: { editingJoin = JoinTarget(id: $0) })
                        if model.panZoom != nil {
                            ScrollView(.vertical) { PanZoomPanel(model: model, compact: true) }
                                .glassBand(tint: 0.7, reaching: .bottom)
                        } else {
                            inspector
                            fittedToolRow(identifier: "editor.tools") { mainTools }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VStack(spacing: 0) {
                    preview
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    transport
                    TimelineStrip(model: model, onJoinTap: { editingJoin = JoinTarget(id: $0) })
                    if model.panZoom != nil {
                        // Pan & Zoom takes the place of the tools while it
                        // is open; the video and the timeline stay in view.
                        PanZoomPanel(model: model)
                            .glassBand(tint: 0.7, reaching: .bottom)
                    } else {
                        inspector
                        tools
                    }
                }
            }
        }
        .background(StudioBackdrop())
        .navigationTitle(model.project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        // On its side the phone has no height to spare for a title bar: the
        // workspace has its own Back and Export.
        .toolbar(usesWorkspace ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                doctorButton
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Export") {
                    model.pause()
                    showExport = true
                }
                .fontWeight(.semibold)
                .disabled(!hasClips || model.isRecordingVoice)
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
            matching: photoPickerKind == .image || photoPickerKind == .photoClip ? .images : .videos,
            preferredItemEncoding: .current
        )
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            pickedItems = []
            let kind = photoPickerKind
            Task { await model.importPicked(items, kind: kind) }
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: fileTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                let kind = filePickerKind
                Task { await model.importFiles(urls, kind: kind) }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(project: model.project, mediaDirectory: model.mediaDirectory)
                .studioSheet()
        }
        .sheet(isPresented: $showDoctor) {
            EditDoctorSheet(model: model)
                .studioSheet()
        }
        .sheet(item: $editingOverlay) { overlay in
            OverlayEditorSheet(model: model, overlay: overlay)
                .studioSheet()
        }
        .sheet(item: $editingClip) { clip in
            ClipToolsSheet(model: model, clip: clip)
                .studioSheet()
        }
        .sheet(item: $editingJoin) { join in
            TransitionSheet(model: model, clipID: join.id)
                .studioSheet()
        }
        .sheet(isPresented: $showCaptions) {
            CaptionSheet(model: model)
                .studioSheet()
        }
        .alert("Please note", isPresented: errorBinding) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onAppear { model.activate() }
        .onDisappear {
            model.applyPanZoom()
            model.teardown()
        }
        .onChange(of: model.selection) { _, selection in
            // Choosing something else keeps the framing set so far.
            if let session = model.panZoom, selection != .clip(session.clipID) {
                model.applyPanZoom()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                model.applyPanZoom()
                model.finishVoiceOver()
                model.pause()
                model.saveNow()
            }
        }
    }

    // MARK: Landscape workspace

    /// A phone on its side gets the workspace, except at the largest text
    /// sizes, where its panel would not hold the tools.
    private var usesWorkspace: Bool {
        verticalSizeClass == .compact && !dynamicTypeSize.isAccessibilitySize
    }

    /// Controls down the left, the video beside a panel of tools, and the
    /// timeline across the whole width underneath.
    private var workspace: some View {
        HStack(spacing: 0) {
            rail
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    preview
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if (showPanel || model.panZoom != nil) && !previewOnly {
                        toolPanel
                            .frame(width: 336)
                            .frame(maxHeight: .infinity)
                            .glassBand(tint: 0.8, reaching: [.top, .trailing])
                            .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    }
                }
                if !previewOnly {
                    TimelineStrip(model: model, compact: true, onJoinTap: { editingJoin = JoinTarget(id: $0) })
                        .overlay(alignment: .topLeading) {
                            timecode
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.panel.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                                // Clear of the row buttons at the left end.
                                .padding(.leading, TimelineStrip.headerWidth(compact: true) + 6)
                                .allowsHitTesting(false)
                        }
                }
            }
        }
    }

    private var rail: some View {
        VStack(spacing: 0) {
            railButton("chevron.backward", name: "Back to projects", identifier: "editor.back") {
                dismiss()
            }
            .disabled(model.isRecordingVoice)
            Spacer(minLength: 0)
            playButton
            railButton("arrow.uturn.backward", name: "Undo", identifier: "editor.undo") { model.undo() }
                .disabled(!model.canUndo || model.isRecordingVoice)
            railButton("arrow.uturn.forward", name: "Redo", identifier: "editor.redo") { model.redo() }
                .disabled(!model.canRedo || model.isRecordingVoice)
            Spacer(minLength: 0)
            railButton(
                "sidebar.trailing",
                name: showPanel ? "Hide the tools" : "Show the tools",
                identifier: "editor.panel.toggle"
            ) {
                withAnimation(Theme.motion(reduced: reduceMotion)) { showPanel.toggle() }
            }
            .disabled(previewOnly)
            railButton(
                previewOnly ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                name: previewOnly ? "Show the timeline" : "Preview on the whole screen",
                identifier: "editor.preview.full"
            ) {
                withAnimation(Theme.motion(reduced: reduceMotion)) { previewOnly.toggle() }
            }
        }
        .frame(width: 52)
        .frame(maxHeight: .infinity)
        .tint(Theme.ink)
        .glassBand(tint: 0.6, reaching: .all)
    }

    private func railButton(_ systemImage: String, name: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body)
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityIdentifier(identifier)
    }

    /// Export, guide lines, the controls for the selected item, and every
    /// tool. Scrolls only if an item's controls leave no room.
    private var toolPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if model.isRecordingVoice {
                    recordingLabel
                } else {
                    Text(model.project.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(Theme.subtle)
                }
                Spacer(minLength: 0)
                guideMenu
                doctorButton
                Button("Export") {
                    model.pause()
                    showExport = true
                }
                .font(.subheadline)
                .buttonStyle(PrimaryGlassButtonStyle())
                .disabled(!hasClips || model.isRecordingVoice)
                .accessibilityIdentifier("editor.export")
            }
            .padding(.leading, 12)
            .padding(.trailing, 8)
            .frame(minHeight: 44)
            .tint(Theme.ink)
            if model.panZoom != nil {
                // Always the same view, so opening More does not swap the
                // panel for a scrolling copy that has forgotten it is open.
                ScrollView(.vertical) { panelBody }
            } else {
                ViewThatFits(in: .vertical) {
                    panelBody
                    ScrollView(.vertical) { panelBody }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private var panelBody: some View {
        if model.panZoom != nil {
            PanZoomPanel(model: model, compact: true)
        } else {
            VStack(spacing: 0) {
                inspector
                Spacer(minLength: 0)
                toolRow { mainTools }
                toolRow { selectionTools }
            }
        }
    }

    // MARK: Preview

    private var preview: some View {
        ZStack {
            Color.black
            if hasClips {
                PlayerLayerView(player: model.player)
                if model.panZoom != nil {
                    // Pinching and dragging now frame the clip itself.
                    PanZoomSurface(model: model)
                } else {
                    GeometryReader { geometry in
                        OverlayCanvas(model: model, size: geometry.size)
                    }
                }
                if let guide = model.project.guide, guide != .none {
                    SafeGuideOverlay(guide: guide)
                }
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
                        .foregroundStyle(Color.white.opacity(0.78))
                    Text("Add a video to begin")
                        .foregroundStyle(Color.white.opacity(0.78))
                    Menu {
                        videoSourceButtons
                    } label: {
                        Label("Add video", systemImage: "plus")
                            .padding(.horizontal, 8)
                    }
                    .disabled(model.isImporting)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentStrong)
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
        HStack(spacing: 2) {
            timecode
            if model.isRecordingVoice {
                recordingLabel
            }
            Spacer()
            guideMenu
            Button {
                model.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(!model.canUndo || model.isRecordingVoice)
            .accessibilityLabel("Undo")
            .accessibilityIdentifier("editor.undo")
            Button {
                model.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(!model.canRedo || model.isRecordingVoice)
            .accessibilityLabel("Redo")
            .accessibilityIdentifier("editor.redo")
            playButton
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .tint(Theme.ink)
    }

    private var timecode: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Too wide for one line beside the buttons at these sizes.
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.playhead.timecode)
                    Text("/ \(model.duration.timecode)")
                }
            } else {
                Text("\(model.playhead.timecode) / \(model.duration.timecode)")
            }
        }
        .font(.footnote.monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(Theme.subtle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position \(model.playhead.shortLabel) of \(model.duration.shortLabel)")
        .accessibilityIdentifier("editor.timecode")
    }

    private var recordingLabel: some View {
        Label("Recording", systemImage: "record.circle.fill")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.red)
            .lineLimit(1)
            .fixedSize()
            .accessibilityIdentifier("editor.recording")
    }

    /// Opens Edit Doctor, which looks the project over before an export.
    private var doctorButton: some View {
        Button {
            model.pause()
            showDoctor = true
        } label: {
            Image(systemName: "stethoscope")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!hasClips || model.isRecordingVoice)
        .accessibilityLabel("Edit Doctor")
        .accessibilityHint("Checks the project for problems before you export")
        .accessibilityIdentifier("editor.doctor")
    }

    private var guideMenu: some View {
        Menu {
            Picker("Guide lines", selection: guideBinding) {
                ForEach(SafeGuide.allCases) { guide in
                    Text(guide.title).tag(guide)
                }
            }
        } label: {
            Image(systemName: "rectangle.dashed")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Guide lines")
        .accessibilityIdentifier("editor.guide")
    }

    private var playButton: some View {
        Button {
            model.togglePlayback()
        } label: {
            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                .font(.title2)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!hasClips || model.isRecordingVoice)
        .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
        .accessibilityIdentifier("editor.playPause")
    }

    // MARK: Inspector for the selected item

    @ViewBuilder
    private var inspector: some View {
        if let clip = model.selectedClip {
            ClipVolumeRow(clip: clip, model: model)
                .id(clip.id)
        } else if let overlay = model.selectedOverlay {
            HStack(spacing: 12) {
                Image(systemName: overlay.kindSymbol)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title(for: overlay))
                        .font(.footnote)
                        .lineLimit(1)
                    Text("\(overlay.start.timecode) to \(overlay.end.timecode)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.subtle)
                }
                Spacer()
                Menu {
                    Button {
                        model.toggleKeyframe(forOverlay: overlay.id)
                    } label: {
                        Label(
                            model.hasKeyframeAtPlayhead(overlay) ? "Remove the keyframe here" : "Add a keyframe here",
                            systemImage: model.hasKeyframeAtPlayhead(overlay) ? "diamond.fill" : "diamond"
                        )
                    }
                    .disabled(!model.playheadIsOn(overlay))
                    if overlay.isAnimated {
                        Button(role: .destructive) {
                            model.clearKeyframes(forOverlay: overlay.id)
                        } label: {
                            Label("Remove all animation", systemImage: "xmark.circle")
                        }
                    }
                    Text("Set keyframes at two or more moments, moving or resizing the item at each. It glides between them.")
                } label: {
                    Label(
                        overlay.isAnimated ? "\(overlay.keyframes.count)" : "Animate",
                        systemImage: model.hasKeyframeAtPlayhead(overlay) ? "diamond.fill" : "diamond"
                    )
                    .font(.footnote)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(overlay.isAnimated ? "Animation, \(overlay.keyframes.count) keyframes" : "Animate")
                .accessibilityIdentifier("editor.overlay.keyframes")
                Button("Edit") {
                    model.pause()
                    editingOverlay = overlay
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("editor.overlay.edit")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .tint(Theme.accent)
        } else if let audio = model.selectedAudio {
            AudioClipRows(audio: audio, model: model)
                .id(audio.id)
        } else if hasClips {
            Text("Tap an item to select it, then drag its ends to trim. Pinch the timeline to zoom.")
                .font(.caption)
                .foregroundStyle(Theme.subtle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    // MARK: Tools

    /// Tools that add to the project or cut it.
    @ViewBuilder
    private var mainTools: some View {
        addMenu {
            ToolLabel(title: "Add", systemImage: "plus.rectangle.on.rectangle")
        }
        .accessibilityIdentifier("editor.tool.add")
        .disabled(busy)

        ToolButton(title: "Text", systemImage: "textformat", identifier: "editor.tool.text", disabled: !hasClips || busy) {
            addText()
        }
        ToolButton(
            title: model.isRecordingVoice ? "Stop" : "Voice",
            systemImage: model.isRecordingVoice ? "stop.circle.fill" : "mic",
            identifier: "editor.tool.voice",
            disabled: !hasClips || model.isImporting
        ) {
            model.toggleVoiceOver()
        }
        ToolButton(title: "Split", systemImage: "scissors", identifier: "editor.tool.split", disabled: !hasClips || busy) {
            model.splitAtPlayhead()
        }
        ToolButton(title: "Delete", systemImage: "trash", identifier: "editor.tool.delete", disabled: model.selection == nil || busy) {
            model.deleteSelected()
        }
    }

    /// Tools that work on the selected item.
    @ViewBuilder
    private var selectionTools: some View {
        ToolButton(title: "Adjust", systemImage: "slider.horizontal.3", identifier: "editor.tool.adjust", disabled: model.selectedClip == nil || busy) {
            model.pause()
            editingClip = model.selectedClip
        }
        ToolButton(
            title: "Pan/Zoom", systemImage: "arrow.up.left.and.down.right.magnifyingglass",
            identifier: "editor.tool.panZoom", disabled: !model.canPanZoomSelection || busy || model.isImporting
        ) {
            // The panel needs the tools' place, so make sure it is showing.
            previewOnly = false
            showPanel = true
            model.beginPanZoom()
        }
        soundMenu
        ToolButton(title: "Duplicate", systemImage: "plus.square.on.square", identifier: "editor.tool.duplicate", disabled: model.selection == nil || busy) {
            model.duplicateSelected()
        }
        ToolButton(title: "Earlier", systemImage: "arrow.left.to.line", identifier: "editor.tool.moveEarlier", disabled: !model.canMoveSelected(by: -1) || busy) {
            model.moveSelected(by: -1)
        }
        ToolButton(title: "Later", systemImage: "arrow.right.to.line", identifier: "editor.tool.moveLater", disabled: !model.canMoveSelected(by: 1) || busy) {
            model.moveSelected(by: 1)
        }
    }

    /// The tools in portrait. Every tool is on screen without scrolling: in
    /// one row where the screen is wide enough, otherwise in two. At the
    /// accessibility text sizes two rows would leave no room for the video,
    /// so there the tools are one row that scrolls.
    private var tools: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                scrollingToolRow(identifier: "editor.tools") {
                    mainTools
                    selectionTools
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    toolRow {
                        mainTools
                        selectionTools
                    }
                    VStack(spacing: 0) {
                        toolRow { mainTools }
                        toolRow { selectionTools }
                    }
                    scrollingToolRow(identifier: "editor.tools") {
                        mainTools
                        selectionTools
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .glassBand(tint: 0.7, reaching: .bottom)
    }

    /// One row of tools: laid out across the width when they fit, scrolling
    /// when they do not.
    private func fittedToolRow<Content: View>(identifier: String, @ViewBuilder _ content: () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            toolRow(content)
            scrollingToolRow(identifier: identifier, content)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .glassBand(tint: 0.7, reaching: .bottom)
    }

    private func toolRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 4) {
            content()
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 60)
    }

    private func scrollingToolRow<Content: View>(identifier: String, @ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            toolRow(content)
        }
        .overlay(alignment: .trailing) {
            // A fade at the edge shows that the row scrolls to more tools.
            LinearGradient(
                colors: [Theme.rail.opacity(0), Theme.rail.opacity(0.9)],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(width: 28)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .accessibilityIdentifier(identifier)
    }

    /// Tools that work on the sound of the selected clip.
    private var soundMenu: some View {
        Menu {
            Button {
                model.detachAudioFromSelectedClip()
            } label: {
                Label("Separate the sound from the clip", systemImage: "rectangle.split.1x2")
            }
            .disabled(!model.selectedClipHasSound)
            Button {
                Task { await model.removeSilencesFromSelectedClip() }
            } label: {
                Label("Cut out silences", systemImage: "waveform.badge.minus")
            }
            .disabled(!model.selectedClipHasSound)
            Button {
                model.pause()
                showCaptions = true
            } label: {
                Label("Make captions from speech", systemImage: "captions.bubble")
            }
            .disabled(!model.canMakeCaptions)
        } label: {
            ToolLabel(title: "Sound", systemImage: "waveform")
        }
        .tint(Theme.ink)
        .disabled(busy || model.isImporting || !(model.selectedClipHasSound || model.canMakeCaptions))
        .accessibilityIdentifier("editor.tool.sound")
    }

    /// While a voice-over is recorded, only Stop is available.
    private var busy: Bool { model.isRecordingVoice }

    private var guideBinding: Binding<SafeGuide> {
        Binding(get: { model.project.guide ?? .none }, set: { model.setGuide($0) })
    }

    private func addText() {
        if model.addText(), let overlay = model.selectedOverlay {
            editingOverlay = overlay
        }
    }

    private func pickFromPhotos(_ kind: ImportKind) {
        model.pause()
        photoPickerKind = kind
        showPhotoPicker = true
    }

    private func pickFromFiles(_ kind: ImportKind) {
        model.pause()
        filePickerKind = kind
        showFilePicker = true
    }

    @ViewBuilder
    private var videoSourceButtons: some View {
        Button {
            pickFromPhotos(.video)
        } label: {
            Label("Video from Photos", systemImage: "photo.on.rectangle")
        }
        Button {
            pickFromFiles(.video)
        } label: {
            Label("Video from Files", systemImage: "folder")
        }
    }

    private func addMenu<LabelView: View>(@ViewBuilder label: () -> LabelView) -> some View {
        Menu {
            Section("Video") {
                videoSourceButtons
            }
            Section("Photo as a clip") {
                Button {
                    pickFromPhotos(.photoClip)
                } label: {
                    Label("Photo from Photos", systemImage: "photo.badge.plus")
                }
                .accessibilityIdentifier("editor.add.photoClip.photos")
                Button {
                    pickFromFiles(.photoClip)
                } label: {
                    Label("Photo from Files", systemImage: "folder.badge.plus")
                }
                .accessibilityIdentifier("editor.add.photoClip.files")
            }
            // Titles, photos and audio sit on top of the video, so they need
            // a video first.
            if hasClips {
                Section("On top of the video") {
                    Button {
                        addText()
                    } label: {
                        Label("Text", systemImage: "textformat")
                    }
                    Button {
                        pickFromPhotos(.image)
                    } label: {
                        Label("Photo from Photos", systemImage: "photo")
                    }
                    Button {
                        pickFromFiles(.image)
                    } label: {
                        Label("Photo from Files", systemImage: "folder")
                    }
                    Button {
                        pickFromPhotos(.videoOnTop)
                    } label: {
                        Label("Video on top, from Photos", systemImage: "pip")
                    }
                    .accessibilityIdentifier("editor.add.videoOnTop.photos")
                    Button {
                        pickFromFiles(.videoOnTop)
                    } label: {
                        Label("Video on top, from Files", systemImage: "pip")
                    }
                    .accessibilityIdentifier("editor.add.videoOnTop.files")
                }
                Section("Sound") {
                    Button {
                        pickFromFiles(.audio)
                    } label: {
                        Label("Audio from Files", systemImage: "music.note")
                    }
                }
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
            .glass(RoundedRectangle(cornerRadius: 20, style: .continuous), tint: 0.5)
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
                .foregroundStyle(Theme.subtle)
                .frame(width: 48, alignment: .trailing)

            // The cuts made at the playhead, one tap away.
            Menu {
                Button {
                    model.removePart(.before)
                } label: {
                    Label("Remove what comes before the playhead", systemImage: "arrow.left.to.line")
                }
                .accessibilityIdentifier("editor.clip.cut.before")
                Button {
                    model.removePart(.after)
                } label: {
                    Label("Remove what comes after the playhead", systemImage: "arrow.right.to.line")
                }
                .accessibilityIdentifier("editor.clip.cut.after")
                Button {
                    model.freezeFrameAtPlayhead()
                } label: {
                    Label("Hold the frame at the playhead", systemImage: "pause.rectangle")
                }
                .accessibilityIdentifier("editor.clip.cut.freeze")
            } label: {
                Image(systemName: "scissors.badge.ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(!model.playheadIsOn(clip) || model.isRecordingVoice)
            .accessibilityLabel("Cut at the playhead")
            .accessibilityIdentifier("editor.clip.cut")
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

/// Volume, mute and fades for one added audio clip. Each edit is committed
/// when the finger lifts, so one drag is one undo step.
private struct AudioClipRows: View {
    let audio: AudioClip
    let model: EditorViewModel

    @State private var volume: Double
    @State private var fadeIn: Double
    @State private var fadeOut: Double

    init(audio: AudioClip, model: EditorViewModel) {
        self.audio = audio
        self.model = model
        _volume = State(initialValue: audio.volume)
        _fadeIn = State(initialValue: audio.fadeIn.seconds)
        _fadeOut = State(initialValue: audio.fadeOut.seconds)
    }

    /// A fade may use at most half of the clip, and at most five seconds.
    private var longestFade: Double {
        max(min(audio.duration.seconds / 2, 5), 0.1)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    model.setAudioMuted(!audio.isMuted, forAudio: audio.id)
                } label: {
                    Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(audio.isMuted ? "Unmute audio" : "Mute audio")
                .accessibilityIdentifier("editor.audio.mute")

                Slider(value: $volume, in: 0...2) { editing in
                    if !editing {
                        model.setAudioVolume(volume, forAudio: audio.id)
                    }
                }
                .disabled(audio.isMuted)
                .accessibilityLabel("Audio volume")
                .accessibilityValue("\(Int((volume * 100).rounded())) percent")
                .accessibilityIdentifier("editor.audio.volume")

                Text("\(Int((volume * 100).rounded()))%")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.subtle)
                    .frame(width: 48, alignment: .trailing)
            }
            HStack(spacing: 10) {
                fadeSlider(title: "Fade in", value: $fadeIn, identifier: "editor.audio.fadeIn")
                fadeSlider(title: "Fade out", value: $fadeOut, identifier: "editor.audio.fadeOut")
            }
            .frame(minHeight: 40)
            HStack(spacing: 12) {
                Picker("Kind of sound", selection: Binding(
                    get: { audio.role },
                    set: { model.setAudioRole($0, forAudio: audio.id) }
                )) {
                    ForEach(AudioRole.allCases) { role in
                        Text(role.title).tag(role)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 170)
                .accessibilityIdentifier("editor.audio.role")
                if audio.role == .music {
                    Toggle("Lower under voice", isOn: Binding(
                        get: { audio.ducksUnderVoice },
                        set: { model.setAudioDucking($0, forAudio: audio.id) }
                    ))
                    .font(.caption)
                    .accessibilityIdentifier("editor.audio.ducking")
                } else {
                    Text("Music set to lower under voice dips while this plays.")
                        .font(.caption2)
                        .foregroundStyle(Theme.subtle)
                }
            }
            .frame(minHeight: 40)
        }
        .padding(.horizontal, 16)
        .tint(Theme.accent)
        .onChange(of: audio) { _, newValue in
            // Keeps the sliders right after Undo, Redo or a trim.
            volume = newValue.volume
            fadeIn = newValue.fadeIn.seconds
            fadeOut = newValue.fadeOut.seconds
        }
    }

    private func fadeSlider(title: String, value: Binding<Double>, identifier: String) -> some View {
        let seconds = String(format: "%.1f", value.wrappedValue)
        return HStack(spacing: 6) {
            Text(verbatim: "\(title) \(seconds)s")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.subtle)
                .fixedSize()
            Slider(value: value, in: 0...longestFade) { editing in
                if !editing {
                    model.setAudioFades(
                        fadeIn: MediaTime(seconds: fadeIn),
                        fadeOut: MediaTime(seconds: fadeOut),
                        forAudio: audio.id
                    )
                }
            }
            .accessibilityLabel(title)
            .accessibilityValue(Text(verbatim: "\(seconds) seconds"))
            .accessibilityIdentifier(identifier)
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
                .lineLimit(1)
                // Six tools share the narrow landscape panel.
                .minimumScaleFactor(0.75)
        }
        // The padding keeps neighbouring names apart at large text sizes.
        .padding(.horizontal, 5)
        .frame(minWidth: 46, maxWidth: .infinity, minHeight: 52)
        .contentShape(Rectangle())
        // The tool names stop growing at a point; pressing and holding a tool
        // shows its name large for people who use the biggest sizes.
        .accessibilityShowsLargeContentViewer {
            Label(title, systemImage: systemImage)
        }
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
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .tint(Theme.ink)
        .accessibilityIdentifier(identifier)
    }
}

/// Chooses the language and makes captions for the selected clip.
private struct CaptionSheet: View {
    let model: EditorViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var languages: [CaptionLanguage]?
    @State private var chosen = ""

    var body: some View {
        NavigationStack {
            Form {
                if let languages {
                    if languages.isEmpty {
                        Section {
                            Text("This iPhone has no language it can turn into text by itself, so captions are not available here. Nirvaish Studio does not send your sound to a server to do it.")
                        }
                    } else {
                        Section {
                            Picker("Language spoken", selection: $chosen) {
                                ForEach(languages) { language in
                                    Text(language.name).tag(language.identifier)
                                }
                            }
                            .accessibilityIdentifier("captions.language")
                        } footer: {
                            Text("Only languages this iPhone recognises by itself are listed. The speech is turned into text on the phone; nothing is uploaded. Each caption becomes a title you can edit.")
                        }
                        Section {
                            Button("Make captions") {
                                guard let language = languages.first(where: { $0.identifier == chosen }) else { return }
                                dismiss()
                                Task { await model.makeCaptions(language: language) }
                            }
                            .accessibilityIdentifier("captions.make")
                        }
                    }
                } else {
                    ProgressView("Checking which languages this iPhone recognises…")
                }
            }
            .navigationTitle("Captions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("captions.cancel")
                }
            }
        }
        .presentationDetents([.medium])
        .tint(Theme.accent)
        .task {
            let found = await Task.detached { CaptionService.availableLanguages() }.value
            languages = found
            chosen = found.first?.identifier ?? ""
        }
    }
}
