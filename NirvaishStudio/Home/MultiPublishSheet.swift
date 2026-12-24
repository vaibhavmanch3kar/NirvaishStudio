import SwiftUI

/// MultiPublish: makes separate projects for other platforms out of one
/// project. Each version is a full copy with its own shape, margins and
/// placement, and is edited on its own afterwards; the original is not
/// changed.
struct MultiPublishSheet: View {
    let summary: ProjectSummary

    @Environment(ProjectStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var framing = VariantFraming.fill
    @State private var made: [String] = []
    @State private var problem: String?

    private var targets: [CreatorPreset] { ProjectVariant.targets }

    var body: some View {
        NavigationStack {
            Form {
                if made.isEmpty {
                    Section {
                        ForEach(targets) { preset in
                            targetRow(preset)
                        }
                    } header: {
                        Text("Make a version for")
                    } footer: {
                        Text("\"\(summary.name)\" is \(summary.canvas.title). Each version is a separate project with its own copy of the videos, so it uses about as much storage again.")
                    }

                    Section {
                        Picker("Pictures", selection: $framing) {
                            ForEach(VariantFraming.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                        .accessibilityIdentifier("multipublish.framing")
                    } footer: {
                        Text(framing.detail + " Titles are moved inside the new safe area. Look each version over before exporting it: an automatic crop cannot know what matters in your picture.")
                    }
                } else {
                    Section {
                        ForEach(made, id: \.self) { name in
                            Label(name, systemImage: "checkmark.circle.fill")
                                // One element for VoiceOver, not an icon and a text.
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("multipublish.made")
                        }
                    } header: {
                        Text(made.count == 1 ? "1 version made" : "\(made.count) versions made")
                    } footer: {
                        Text("They are on the home screen. The original project is unchanged.")
                    }
                }

                if let problem {
                    Section {
                        Text(problem)
                            .accessibilityIdentifier("multipublish.problem")
                    }
                }
            }
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(made.isEmpty ? "Cancel" : "Done") { dismiss() }
                        .accessibilityIdentifier("multipublish.close")
                }
                if made.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(chosen.count > 1 ? "Make \(chosen.count)" : "Make") {
                            makeVersions()
                        }
                        .fontWeight(.semibold)
                        .disabled(chosen.isEmpty)
                        .accessibilityLabel(chosen.count == 1 ? "Make 1 version" : "Make \(chosen.count) versions")
                        .accessibilityIdentifier("multipublish.make")
                    }
                }
            }
        }
    }

    private func targetRow(_ preset: CreatorPreset) -> some View {
        let isOn = chosen.contains(preset.id)
        return Button {
            if isOn {
                chosen.remove(preset.id)
            } else {
                chosen.insert(preset.id)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Theme.accentStrong : Theme.subtle)
                    .imageScale(.large)
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.title)
                        .foregroundStyle(Theme.ink)
                    Text(preset.canvas == summary.canvas ? "\(preset.detail). Same shape as this project." : preset.detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.subtle)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("multipublish.target.\(preset.id)")
    }

    private func makeVersions() {
        problem = nil
        var names: [String] = []
        for preset in targets where chosen.contains(preset.id) {
            do {
                let version = try store.makeVersion(of: summary.id, for: preset, framing: framing)
                names.append(version.name)
            } catch {
                problem = "\(preset.title) could not be made. \(error.localizedDescription)"
                break
            }
        }
        made = names
        if !names.isEmpty {
            Haptics.success()
        }
    }
}
