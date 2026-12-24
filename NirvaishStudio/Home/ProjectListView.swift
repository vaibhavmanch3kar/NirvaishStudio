import SwiftUI
import UIKit

enum ProjectSort: String, CaseIterable, Identifiable {
    case modified
    case created
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .modified: return "Last edited"
        case .created: return "Date created"
        case .name: return "Name"
        }
    }
}

struct ProjectListView: View {
    @Environment(ProjectStore.self) private var store

    @State private var path: [UUID] = []
    @State private var searchText = ""
    @AppStorage("projectSort") private var sortRaw = ProjectSort.modified.rawValue
    @State private var showNewProject = false
    @State private var showSettings = false
    @State private var renameTarget: ProjectSummary?
    @State private var renameText = ""
    @State private var deleteTarget: ProjectSummary?
    @State private var versionsTarget: ProjectSummary?
    @State private var errorMessage: String?

    private var sort: ProjectSort { ProjectSort(rawValue: sortRaw) ?? .modified }

    private var visibleProjects: [ProjectSummary] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let filtered = query.isEmpty
            ? store.summaries
            : store.summaries.filter { $0.name.localizedCaseInsensitiveContains(query) }
        switch sort {
        case .modified: return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .created: return filtered.sorted { $0.createdAt > $1.createdAt }
        case .name: return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(StudioBackdrop())
                .navigationTitle("Nirvaish Studio")
                .navigationDestination(for: UUID.self) { id in
                    EditorScreen(projectID: id)
                }
                .searchable(text: $searchText, prompt: "Search projects")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                        .accessibilityIdentifier("home.settings")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Picker("Sort by", selection: $sortRaw) {
                                ForEach(ProjectSort.allCases) { option in
                                    Text(option.title).tag(option.rawValue)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                        }
                        .accessibilityLabel("Sort projects")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showNewProject = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New project")
                        .accessibilityIdentifier("home.newProject")
                    }
                }
        }
        .sheet(isPresented: $showNewProject) {
            NewProjectSheet { name, canvas, frameRate, preset in
                do {
                    let project = try store.create(name: name, canvas: canvas, frameRate: frameRate, preset: preset)
                    path = [project.id]
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .studioSheet()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .studioSheet()
        }
        .sheet(item: $versionsTarget) { summary in
            MultiPublishSheet(summary: summary)
                .studioSheet()
        }
        .alert("Rename project", isPresented: renameBinding) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let target = renameTarget {
                    perform { try store.rename(id: target.id, to: renameText) }
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) {
                renameTarget = nil
            }
        }
        .confirmationDialog(
            "Delete this project?",
            isPresented: deleteBinding,
            titleVisibility: .visible,
            presenting: deleteTarget
        ) { target in
            Button("Delete \"\(target.name)\"", role: .destructive) {
                perform { try store.delete(id: target.id) }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) {
                deleteTarget = nil
            }
        } message: { _ in
            Text("The project and the copies of its videos inside the app are removed. Your originals in Photos or Files are not affected. This cannot be undone.")
        }
        .alert("Something went wrong", isPresented: errorBinding) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.summaries.isEmpty {
            ContentUnavailableView {
                Label("No projects yet", systemImage: "film.stack")
            } description: {
                Text("Create a project, add your videos, then trim, split and export.")
            } actions: {
                Button("New project") { showNewProject = true }
                    .buttonStyle(PrimaryGlassButtonStyle())
                    .accessibilityIdentifier("home.empty.newProject")
            }
        } else if visibleProjects.isEmpty {
            ContentUnavailableView.search(text: searchText)
        } else {
            ScrollView {
                if store.unreadableCount > 0 {
                    Text("\(store.unreadableCount) project(s) on this device could not be read and are not shown.")
                        .font(.footnote)
                        .foregroundStyle(Theme.subtle)
                        .padding(.horizontal)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 16)], spacing: 16) {
                    ForEach(visibleProjects) { summary in
                        Button {
                            path.append(summary.id)
                        } label: {
                            ProjectCard(summary: summary)
                        }
                        .buttonStyle(PressableStyle(tinted: false))
                        .accessibilityIdentifier("home.project.\(summary.name)")
                        .contextMenu {
                            Button {
                                renameText = summary.name
                                renameTarget = summary
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button {
                                perform { _ = try store.duplicate(id: summary.id) }
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            Button {
                                versionsTarget = summary
                            } label: {
                                Label("Versions for other platforms…", systemImage: "rectangle.on.rectangle.angled")
                            }
                            Button(role: .destructive) {
                                deleteTarget = summary
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding()
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var renameBinding: Binding<Bool> {
        Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }
}

private struct ProjectCard: View {
    let summary: ProjectSummary

    @Environment(ProjectStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var thumbnail: UIImage?

    /// At the accessibility text sizes the name and date wrap instead of
    /// being cut short.
    private var textLines: Int { dynamicTypeSize.isAccessibilitySize ? 3 : 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The picture is an overlay so that a wide thumbnail cannot push
            // the card wider than its column.
            Theme.panel
                .frame(height: 120)
                .frame(maxWidth: .infinity)
                .overlay {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "film")
                            .font(.largeTitle)
                            .foregroundStyle(Theme.subtle)
                    }
                }
                .clipped()
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius))
            .overlay(alignment: .bottomTrailing) {
                Text(summary.duration.shortLabel)
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.6), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(6)
            }

            Text(summary.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(textLines)
            Text("\(summary.canvas.title) · \(summary.modifiedAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption)
                .foregroundStyle(Theme.subtle)
                .lineLimit(textLines)
        }
        .padding(8)
        .glassCard()
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name), \(summary.canvas.title), \(summary.clipCount) clips")
        .task(id: "\(summary.modifiedAt.timeIntervalSince1970)-\(store.thumbnailVersion)") {
            let url = store.thumbnailURL(for: summary.id)
            thumbnail = UIImage(contentsOfFile: url.path)
        }
    }
}
