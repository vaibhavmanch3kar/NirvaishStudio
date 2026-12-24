import Observation
import Photos
import SwiftUI

@MainActor
@Observable
final class ExportController {
    enum Phase: Equatable {
        case configuring
        case exporting
        case finished
        case failed(String)
    }

    var settings = ExportSettings()
    private(set) var phase: Phase = .configuring
    private(set) var progress = 0.0
    private(set) var outputURL: URL?
    private(set) var info: ExportedFileInfo?
    /// What the file was asked to be, to compare the finished file with.
    private(set) var expectation: ExportExpectation?
    private(set) var photosMessage: String?
    private(set) var isSavingToPhotos = false

    @ObservationIgnored private var task: Task<Void, Never>?

    func start(project: Project, mediaDirectory: URL) {
        guard phase != .exporting else { return }
        phase = .exporting
        progress = 0
        outputURL = nil
        info = nil
        photosMessage = nil
        let settings = self.settings
        expectation = ExportExpectation(project: project, settings: settings)
        task = Task { [weak self] in
            do {
                let url = try await ExportService.export(
                    project: project,
                    mediaDirectory: mediaDirectory,
                    settings: settings
                ) { value in
                    self?.progress = value
                }
                let info = try? await ExportService.inspect(url)
                guard let self else { return }
                self.outputURL = url
                self.info = info
                self.phase = .finished
                Haptics.success()
            } catch is CancellationError {
                self?.phase = .configuring
            } catch {
                self?.phase = .failed(error.localizedDescription)
                Haptics.warning()
            }
        }
    }

    func cancel() {
        task?.cancel()
    }

    func reset() {
        phase = .configuring
    }

    func saveToPhotos() async {
        guard let url = outputURL, !isSavingToPhotos else { return }
        isSavingToPhotos = true
        defer { isSavingToPhotos = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            photosMessage = "Nirvaish Studio is not allowed to add to Photos. You can allow it in Settings, or use Share to save the video elsewhere."
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            photosMessage = "Saved to Photos."
            Haptics.success()
        } catch {
            photosMessage = "Could not save to Photos. \(error.localizedDescription)"
        }
    }
}

struct ExportSheet: View {
    let project: Project
    let mediaDirectory: URL

    @Environment(\.dismiss) private var dismiss
    @State private var controller: ExportController

    init(project: Project, mediaDirectory: URL) {
        self.project = project
        self.mediaDirectory = mediaDirectory
        let controller = ExportController()
        // A project started from a preset opens with that preset's export
        // settings; they can still be changed here.
        if let preset = project.preset {
            controller.settings.resolution = ExportResolution(rawValue: preset.exportResolution) ?? .p1080
            controller.settings.frameRate = preset.exportFrameRate
        }
        _controller = State(initialValue: controller)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch controller.phase {
                case .configuring:
                    settingsSection
                case .exporting:
                    exportingSection
                case .finished:
                    finishedSection
                case .failed(let message):
                    failedSection(message)
                }
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        controller.cancel()
                        dismiss()
                    }
                    .accessibilityIdentifier("export.close")
                }
            }
            .interactiveDismissDisabled(controller.phase == .exporting)
        }
    }

    /// iOS slows the processor down when the phone is hot, and exporting
    /// heats it further.
    private static var deviceIsHot: Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    private var outputSize: PixelSize {
        project.canvas.renderSize(shortSide: controller.settings.resolution.shortSide)
    }

    @ViewBuilder
    private var settingsSection: some View {
        @Bindable var bindable = controller
        Section {
            Picker("Resolution", selection: $bindable.settings.resolution) {
                ForEach(ExportResolution.allCases) { resolution in
                    Text(resolution.title).tag(resolution)
                }
            }
            Picker("Frame rate", selection: $bindable.settings.frameRate) {
                ForEach(ExportSettings.frameRates, id: \.self) { rate in
                    Text("\(rate) fps").tag(rate)
                }
            }
            Picker("Format", selection: $bindable.settings.codec) {
                ForEach(ExportCodec.allCases) { codec in
                    Text(codec.title).tag(codec)
                }
            }
            Picker("File type", selection: $bindable.settings.container) {
                ForEach(ExportContainer.allCases) { container in
                    Text(container.title).tag(container)
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Output: \(outputSize.width) × \(outputSize.height), \(project.timeline.duration.shortLabel) long. H.264 plays everywhere; HEVC makes a smaller file. Keep the app open while it exports; iOS may pause an export when the app is in the background.")
                if let leftOut = project.timeline.leftOutSummary {
                    Text(leftOut)
                        .accessibilityIdentifier("export.leftOut")
                }
            }
        }
        if Self.deviceIsHot {
            Section {
                Label(
                    "This iPhone is warm. The export will be slower than usual; letting the phone cool first helps.",
                    systemImage: "thermometer.high"
                )
                .font(.footnote)
                .accessibilityIdentifier("export.hot")
            }
        }
        Section {
            Button {
                controller.start(project: project, mediaDirectory: mediaDirectory)
            } label: {
                Label("Export video", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(PrimaryGlassButtonStyle())
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("export.start")
        }
    }

    private var exportingSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                ProgressView(value: controller.progress)
                Text("Exporting… \(Int((controller.progress * 100).rounded()))%")
                    .monospacedDigit()
                    .foregroundStyle(Theme.subtle)
            }
            .padding(.vertical, 8)
            Button("Cancel export", role: .destructive) {
                controller.cancel()
            }
            .accessibilityIdentifier("export.cancel")
        }
    }

    @ViewBuilder
    private var finishedSection: some View {
        Section("Your video is ready") {
            if let info = controller.info {
                LabeledContent("Size", value: "\(info.width) × \(info.height)")
                LabeledContent("Length", value: MediaTime(seconds: info.durationSeconds).timecode)
                LabeledContent("Frame rate", value: String(format: "%.0f fps", info.frameRate))
                LabeledContent("Sound", value: info.hasAudio ? "Yes" : "No sound")
                LabeledContent("File size", value: ByteCountFormatter.string(fromByteCount: info.fileSizeBytes, countStyle: .file))
                if let expectation = controller.expectation {
                    let differences = expectation.differences(from: info)
                    if differences.isEmpty {
                        Label("Checked: the size, length, frame rate and sound are what you asked for", systemImage: "checkmark.seal.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtle)
                            .accessibilityIdentifier("export.verified")
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("The file differs from what was asked for", systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.semibold))
                            ForEach(differences, id: \.self) { line in
                                Text(line).font(.footnote)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("export.differs")
                    }
                }
            } else {
                Text("The file was written, but its details could not be read back.")
                    .foregroundStyle(Theme.subtle)
            }
        }
        Section {
            Button {
                Task { await controller.saveToPhotos() }
            } label: {
                Label("Save to Photos", systemImage: "photo.on.rectangle")
            }
            .disabled(controller.isSavingToPhotos)
            .accessibilityIdentifier("export.savePhotos")

            if let url = controller.outputURL {
                ShareLink(item: url) {
                    Label("Share or save to Files", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("export.share")
            }
        } footer: {
            if let message = controller.photosMessage {
                Text(message)
            }
        }
        Section {
            Button("Export again with other settings") {
                controller.reset()
            }
        }
    }

    private func failedSection(_ message: String) -> some View {
        Section("Export failed") {
            Text(message)
            Button("Try again") {
                controller.reset()
            }
            .accessibilityIdentifier("export.retry")
        }
    }
}
