import AVFoundation
import Photos
import Speech
import SwiftUI

/// Private Studio: where the user's work is, what the app may use, and how
/// much room it takes. The permission answers are read from iOS each time
/// the page appears.
struct PrivateStudioView: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var states: [String: PermissionState] = [:]
    @State private var projectsSize: Int64?
    @State private var exportsSize: Int64 = 0

    var body: some View {
        Form {
            Section {
                Text(PrivateStudio.summary)
                    .accessibilityIdentifier("private.summary")
            }

            Section("What stays with you") {
                ForEach(PrivateStudio.statements) { statement in
                    row(statement)
                }
            }

            Section {
                ForEach(PrivateStudio.leaving) { statement in
                    row(statement)
                }
            } header: {
                Text("When something leaves the app")
            } footer: {
                Text("Nothing else does.")
            }

            Section {
                ForEach(PrivateStudio.permissions) { permission in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(permission.title)
                            Spacer(minLength: 8)
                            Text((states[permission.id] ?? .notAsked).title)
                                .foregroundStyle(Theme.subtle)
                        }
                        Text(permission.detail)
                            .font(.footnote)
                            .foregroundStyle(Theme.subtle)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("private.permission.\(permission.id)")
                }
                Button("Change these in iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .accessibilityIdentifier("private.openSettings")
            } header: {
                Text("What the app may use")
            } footer: {
                Text(PrivateStudio.neverAsked)
            }

            Section {
                LabeledContent("Projects and their videos", value: sizeText(projectsSize))
                    .accessibilityIdentifier("private.projectsSize")
                LabeledContent("Finished exports kept in the app", value: sizeText(exportsSize))
            } header: {
                Text("Room used on this iPhone")
            } footer: {
                Text("Deleting a project on the home screen removes its copies of your videos. Deleting the app removes everything it holds.")
            }
        }
        .navigationTitle("Private Studio")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .onChange(of: scenePhase) { _, phase in
            // The answers may have been changed in Settings meanwhile.
            if phase == .active { refresh() }
        }
    }

    private func row(_ statement: PrivacyStatement) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(statement.title)
                Text(statement.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
            }
        } icon: {
            Image(systemName: statement.symbol)
                .foregroundStyle(Theme.accentStrong)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("private.statement.\(statement.id)")
    }

    private func sizeText(_ bytes: Int64?) -> String {
        guard let bytes else { return "…" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func refresh() {
        states = [
            "microphone": Self.microphone,
            "speech": Self.speech,
            "photos": Self.photos,
        ]
        exportsSize = ExportService.exportsSizeBytes()
        projectsSize = store.projectsSizeBytes()
    }

    private static var microphone: PermissionState {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .allowed
        case .denied: return .refused
        case .undetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }

    private static var speech: PermissionState {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return .allowed
        case .denied: return .refused
        case .restricted: return .restricted
        case .notDetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }

    private static var photos: PermissionState {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited: return .allowed
        case .denied: return .refused
        case .restricted: return .restricted
        case .notDetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }
}
