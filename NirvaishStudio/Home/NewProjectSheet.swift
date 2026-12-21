import SwiftUI

struct NewProjectSheet: View {
    /// Called with the name, canvas and frame rate when the user taps Create.
    let onCreate: (String, CanvasPreset, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var canvas: CanvasPreset = .portrait9x16
    @State private var frameRate = 30

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Untitled project", text: $name)
                        .accessibilityIdentifier("newProject.name")
                }

                Section {
                    ForEach(CanvasPreset.allCases) { preset in
                        Button {
                            canvas = preset
                        } label: {
                            HStack(spacing: 14) {
                                CanvasShape(preset: preset, isSelected: preset == canvas)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title).font(.headline)
                                    Text(preset.subtitle).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if preset == canvas {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("newProject.canvas.\(preset.rawValue)")
                        .accessibilityAddTraits(preset == canvas ? .isSelected : [])
                    }
                } header: {
                    Text("Shape")
                } footer: {
                    Text("The shape cannot be changed after the project is created.")
                }

                Section("Frame rate") {
                    Picker("Frame rate", selection: $frameRate) {
                        ForEach([24, 25, 30, 60], id: \.self) { rate in
                            Text("\(rate)").tag(rate)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("New project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        onCreate(name, canvas, frameRate)
                        dismiss()
                    }
                    .accessibilityIdentifier("newProject.create")
                }
            }
        }
    }
}

/// A small outline of the canvas proportions.
private struct CanvasShape: View {
    let preset: CanvasPreset
    let isSelected: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(isSelected ? Theme.accent : Color.secondary, lineWidth: 2)
            .aspectRatio(preset.aspect, contentMode: .fit)
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)
    }
}
