import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue
    @State private var exportsSize: Int64 = 0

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
                    Text("The editing screen always uses a dark workspace.")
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

                Section("Privacy") {
                    Text("Your projects and videos stay on this iPhone. Nirvaish Studio has no account, no tracking, and uploads nothing.")
                    Text("Videos you add are copied into the project, so the originals in Photos or Files are never changed.")
                }
                .foregroundStyle(.secondary)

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
        }
    }

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}
