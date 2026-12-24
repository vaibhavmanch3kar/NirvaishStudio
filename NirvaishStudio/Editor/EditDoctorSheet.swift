import SwiftUI

/// Edit Doctor: looks the project over before it is exported and lists what
/// it found. Looking changes nothing. A fix is made only when its button is
/// tapped, as one ordinary edit that Undo takes back.
struct EditDoctorSheet: View {
    let model: EditorViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var facts: DoctorFacts?
    @State private var note: String?
    @State private var fixesMade = 0
    /// Changed to look at the files again.
    @State private var round = 0

    private var findings: [DoctorFinding] {
        guard let facts else { return [] }
        return ProjectDoctor.examine(model.project, facts: facts)
    }

    var body: some View {
        NavigationStack {
            Form {
                if facts == nil {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking through your project…")
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("doctor.progress")
                    }
                } else if findings.isEmpty {
                    Section {
                        Label("Nothing to fix", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                            .accessibilityIdentifier("doctor.clear")
                        Text("None of the checks below found a problem. The export can still differ from what you expect, so watch the finished video once.")
                            .foregroundStyle(Theme.subtle)
                    }
                } else {
                    ForEach([DoctorFinding.Severity.problem, .warning, .note], id: \.rawValue) { severity in
                        let group = findings.filter { $0.severity == severity }
                        if !group.isEmpty {
                            Section(severity.title) {
                                ForEach(group) { finding in
                                    row(finding)
                                }
                            }
                        }
                    }
                }

                if let note {
                    Section {
                        Text(note)
                            .accessibilityIdentifier("doctor.note")
                    }
                }

                if let facts {
                    checkedSection(facts)
                }
            }
            .navigationTitle("Edit Doctor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Check again") {
                        note = nil
                        facts = nil
                        round += 1
                    }
                    .disabled(facts == nil)
                    .accessibilityIdentifier("doctor.recheck")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("doctor.done")
                }
            }
            .task(id: round) {
                let project = model.project
                let directory = model.mediaDirectory
                let gathered = await ProjectExaminer.facts(for: project, mediaDirectory: directory)
                if !Task.isCancelled {
                    facts = gathered
                }
            }
        }
    }

    private func icon(_ severity: DoctorFinding.Severity) -> String {
        switch severity {
        case .problem: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .note: return "info.circle.fill"
        }
    }

    @ViewBuilder
    private func row(_ finding: DoctorFinding) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(finding.title, systemImage: icon(finding.severity))
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text(finding.detail)
                .font(.subheadline)
                .foregroundStyle(Theme.subtle)
            if finding.target != nil || finding.fix != nil {
                HStack(spacing: 20) {
                    if let target = finding.target {
                        Button("Show me") {
                            model.show(target)
                            dismiss()
                        }
                        .accessibilityIdentifier("doctor.show.\(finding.kind.rawValue)")
                    }
                    if let fix = finding.fix {
                        Button(fix.title) {
                            apply(fix)
                        }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("doctor.fix.\(finding.kind.rawValue)")
                    }
                }
                // Two buttons in one row are each their own target.
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doctor.finding.\(finding.kind.rawValue)")
    }

    private func apply(_ fix: DoctorFix) {
        if model.applyDoctorFix(fix) {
            fixesMade += 1
            note = "Done. Undo in the editor takes it back."
        } else {
            note = model.errorMessage ?? "Nothing needed changing."
            model.errorMessage = nil
        }
    }

    private func checkedSection(_ facts: DoctorFacts) -> some View {
        Section {
            Text("Missing files, free storage, titles near the edge, pictures that leave bars, black or dark clips, sound that is missing, cut off, silent or uneven.")
            if facts.unmeasuredClips > 0 {
                Text("Pictures and sound were measured for the first \(ProjectExaminer.clipLimit) clips only; \(facts.unmeasuredClips) more were not.")
            }
            Text("Three frames of each clip are looked at, and at most two minutes of its sound, so something brief can be missed. The focus check is rough. Everything is worked out on this iPhone.")
        } header: {
            Text("What was checked")
        }
        .font(.footnote)
        .foregroundStyle(Theme.subtle)
    }
}
