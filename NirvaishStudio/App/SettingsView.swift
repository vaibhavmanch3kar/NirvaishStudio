import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue
    @Environment(ProjectStore.self) private var store
    @State private var exportsSize: Int64 = 0
    @State private var confirmRemoveUnreadable = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: $appearance) {
                        ForEach(AppearanceSetting.allCases) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("The editing screen follows this too. The video preview itself always sits on black.")
                }

                Section {
                    LabeledContent(
                        "Exported files kept in the app",
                        value: ByteCountFormatter.string(fromByteCount: exportsSize, countStyle: .file)
                    )
                    Button("Delete exported files", role: .destructive) {
                        ExportService.clearExports()
                        exportsSize = ExportService.exportsSizeBytes()
                    }
                    .disabled(exportsSize == 0)
                    .accessibilityIdentifier("settings.clearExports")
                } header: {
                    Text("Storage")
                } footer: {
                    Text("This removes only the app's own copies of finished exports. Videos you saved to Photos or Files, and your projects, are not touched.")
                }

                if store.unreadableCount > 0 {
                    Section {
                        Button("Remove \(store.unreadableCount) unreadable project(s)", role: .destructive) {
                            confirmRemoveUnreadable = true
                        }
                        .accessibilityIdentifier("settings.removeUnreadable")
                    } footer: {
                        Text("These are projects whose file is damaged or was made by a newer version of the app. They cannot be opened here and still take up room.")
                    }
                }

                Section {
                    NavigationLink {
                        PrivateStudioView()
                    } label: {
                        Label("Private Studio", systemImage: "lock.shield")
                    }
                    .accessibilityIdentifier("settings.privateStudio")
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("Privacy policy", systemImage: "doc.text")
                    }
                    .accessibilityIdentifier("settings.privacyPolicy")
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Your projects and videos stay on this iPhone. Nirvaish Studio has no account, no tracking, and uploads nothing.")
                }

                Section("About") {
                    LabeledContent("Version", value: Self.versionText)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                exportsSize = ExportService.exportsSizeBytes()
            }
            .confirmationDialog(
                "Remove the projects that cannot be opened?",
                isPresented: $confirmRemoveUnreadable,
                titleVisibility: .visible
            ) {
                Button("Remove them", role: .destructive) {
                    store.deleteUnreadable()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Their files and the copies of their videos inside the app are deleted. This cannot be undone. Projects you can open are not touched.")
            }
        }
    }

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}
