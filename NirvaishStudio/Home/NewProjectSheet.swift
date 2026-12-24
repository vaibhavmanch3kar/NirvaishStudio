import SwiftUI

struct NewProjectSheet: View {
    /// Called with the name, canvas, frame rate and chosen preset (if any)
    /// when the user taps Create.
    let onCreate: (String, CanvasPreset, Int, CreatorPreset?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var name = ""
    @State private var canvas: CanvasPreset = .portrait9x16
    @State private var frameRate = 30
    /// Empty means no preset.
    @State private var presetID = ""

    private var preset: CreatorPreset? { CreatorPreset.find(presetID) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Untitled project", text: $name)
                        .accessibilityIdentifier("newProject.name")
                }

                Section {
                    if dynamicTypeSize.isAccessibilitySize {
                        // Side by side, the chosen name is cut short at
                        // these text sizes, so it goes on a line of its own.
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Start from")
                            presetPicker
                                .labelsHidden()
                        }
                    } else {
                        presetPicker
                    }
                } header: {
                    Text("Preset")
                } footer: {
                    Text(preset?.detail ?? "A preset sets the shape, frame rate, guide lines, title style and export size for a kind of video. Everything stays editable.")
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
                                    Text(preset.subtitle).font(.subheadline).foregroundStyle(Theme.subtle)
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
            .onChange(of: presetID) { _, _ in
                if let preset {
                    canvas = preset.canvas
                    frameRate = preset.frameRate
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
                        onCreate(name, canvas, frameRate, preset)
                        dismiss()
                    }
                    .accessibilityIdentifier("newProject.create")
                }
            }
        }
    }
}

extension NewProjectSheet {
    fileprivate var presetPicker: some View {
        Picker("Start from", selection: $presetID) {
            Text("Blank project").tag("")
            ForEach(CreatorPreset.all) { preset in
                Text(preset.title).tag(preset.id)
            }
        }
        .accessibilityIdentifier("newProject.preset")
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
