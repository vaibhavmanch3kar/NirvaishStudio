import Foundation
import Observation

/// What the home screen needs to show a project without opening it.
struct ProjectSummary: Identifiable, Equatable {
    var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var duration: MediaTime
    var clipCount: Int
    var canvas: CanvasPreset

    init(_ project: Project) {
        id = project.id
        name = project.name
        createdAt = project.createdAt
        modifiedAt = project.modifiedAt
        duration = project.timeline.duration
        clipCount = project.timeline.clips.count
        canvas = project.canvas
    }
}

enum ProjectStoreError: LocalizedError, Equatable {
    case notFound
    case newerFormat(Int)
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "This project could not be found on the device."
        case .newerFormat(let version):
            return "This project was saved by a newer version of Nirvaish Studio (format \(version)). Update the app to open it."
        case .unreadable(let detail):
            return "This project file could not be read. \(detail)"
        }
    }
}

/// Upgrades project files saved by older versions. Format 2 only added
/// optional fields, so format 1 files need no rewriting; a format that changes
/// existing fields adds its step here.
enum ProjectMigrator {
    static func decode(_ data: Data, decoder: JSONDecoder) throws -> Project {
        struct Header: Decodable { let formatVersion: Int }
        let header: Header
        do {
            header = try decoder.decode(Header.self, from: data)
        } catch {
            throw ProjectStoreError.unreadable(error.localizedDescription)
        }
        guard header.formatVersion <= Project.currentFormatVersion else {
            throw ProjectStoreError.newerFormat(header.formatVersion)
        }
        do {
            // Fields added by later formats have defaults, so an older file
            // decodes as it is; it is stamped with the current format so the
            // next save writes it in full.
            var project = try decoder.decode(Project.self, from: data)
            project.formatVersion = Project.currentFormatVersion
            return project
        } catch {
            throw ProjectStoreError.unreadable(error.localizedDescription)
        }
    }
}

/// Projects live on the device only, one folder each:
///
///     Projects/<project id>/project.json   editing state (small, saved after every edit)
///     Projects/<project id>/Media/         copies of imported files, never modified
///     Projects/<project id>/thumbnail.jpg  home screen picture
///
/// Rendered exports go to the temporary directory, never into the project.
@MainActor
@Observable
final class ProjectStore {
    private(set) var summaries: [ProjectSummary] = []
    /// Folders that hold a project file the app could not read.
    private(set) var unreadableCount = 0
    /// Bumped when a thumbnail file changes, so cards reload it.
    private(set) var thumbnailVersion = 0

    let rootURL: URL

    @ObservationIgnored private let fileManager = FileManager.default
    @ObservationIgnored private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
    @ObservationIgnored private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(rootURL: URL? = nil) {
        self.rootURL = rootURL ?? Self.defaultRootURL
        try? fileManager.createDirectory(at: self.rootURL, withIntermediateDirectories: true)
        refresh()
    }

    static var defaultRootURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Projects", isDirectory: true)
    }

    // MARK: Locations

    func directory(for id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func mediaDirectory(for id: UUID) -> URL {
        directory(for: id).appendingPathComponent("Media", isDirectory: true)
    }

    func thumbnailURL(for id: UUID) -> URL {
        directory(for: id).appendingPathComponent("thumbnail.jpg")
    }

    private func projectFileURL(for id: UUID) -> URL {
        directory(for: id).appendingPathComponent("project.json")
    }

    // MARK: Listing

    /// Rebuilds the list from disk.
    func refresh() {
        var found: [ProjectSummary] = []
        var unreadable = 0
        let folders = (try? fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil)) ?? []
        for folder in folders {
            guard let id = UUID(uuidString: folder.lastPathComponent) else { continue }
            guard fileManager.fileExists(atPath: projectFileURL(for: id).path) else { continue }
            if let project = try? load(id: id) {
                found.append(ProjectSummary(project))
            } else {
                unreadable += 1
            }
        }
        summaries = found
        unreadableCount = unreadable
    }

    // MARK: Create, read, update, delete

    @discardableResult
    func create(name: String, canvas: CanvasPreset, frameRate: Int, preset: CreatorPreset? = nil) throws -> Project {
        var project = Project(name: Self.cleanName(name), canvas: canvas, frameRate: frameRate)
        project.presetID = preset?.id
        project.guide = preset?.guide
        try fileManager.createDirectory(at: mediaDirectory(for: project.id), withIntermediateDirectories: true)
        try save(project)
        return project
    }

    func load(id: UUID) throws -> Project {
        let url = projectFileURL(for: id)
        guard fileManager.fileExists(atPath: url.path) else { throw ProjectStoreError.notFound }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ProjectStoreError.unreadable(error.localizedDescription)
        }
        var project = try ProjectMigrator.decode(data, decoder: decoder)
        // The folder decides which project this is. A file that names
        // another id (a copy that was interrupted) must never make an edit
        // or a delete land on that other project.
        project.id = id
        return project
    }

    /// Writes the project file atomically, so a crash mid-save leaves the
    /// previous version intact.
    func save(_ project: Project) throws {
        try fileManager.createDirectory(at: directory(for: project.id), withIntermediateDirectories: true)
        let data = try encoder.encode(project)
        try data.write(to: projectFileURL(for: project.id), options: .atomic)
        let summary = ProjectSummary(project)
        if let index = summaries.firstIndex(where: { $0.id == project.id }) {
            summaries[index] = summary
        } else {
            summaries.append(summary)
        }
    }

    func rename(id: UUID, to newName: String) throws {
        var project = try load(id: id)
        project.name = Self.cleanName(newName)
        project.modifiedAt = Date()
        try save(project)
    }

    /// Copies the whole project folder, media included, under a new id.
    @discardableResult
    func duplicate(id: UUID) throws -> Project {
        var copy = try load(id: id)
        copy.name = Self.cleanName(copy.name + " copy")
        return try writeCopy(of: id, as: copy)
    }

    /// Copies a project's folder under a new id and saves `project` into it.
    /// If anything fails, the half-made folder is removed, so no second
    /// folder is ever left holding the original's file.
    @discardableResult
    func writeCopy(of id: UUID, as project: Project) throws -> Project {
        var copy = project
        let newID = UUID()
        let folder = directory(for: newID)
        do {
            try fileManager.copyItem(at: directory(for: id), to: folder)
            copy.id = newID
            copy.createdAt = Date()
            copy.modifiedAt = Date()
            try save(copy)
        } catch {
            try? fileManager.removeItem(at: folder)
            summaries.removeAll { $0.id == newID }
            throw error
        }
        thumbnailVersion += 1
        return copy
    }

    /// Copies a project's file to `project.backup.json` in its folder,
    /// replacing an earlier backup. Used before a repaired project is saved
    /// over the file it was read from.
    func keepBackup(of id: UUID) {
        let source = projectFileURL(for: id)
        let backup = directory(for: id).appendingPathComponent("project.backup.json")
        guard fileManager.fileExists(atPath: source.path) else { return }
        try? fileManager.removeItem(at: backup)
        try? fileManager.copyItem(at: source, to: backup)
    }

    /// Makes a separate project for another platform out of this one. The
    /// original is only read.
    @discardableResult
    func makeVersion(of id: UUID, for preset: CreatorPreset, framing: VariantFraming) throws -> Project {
        let original = try load(id: id)
        var version = ProjectVariant.make(from: original, for: preset, framing: framing)
        version.name = Self.cleanName(version.name)
        return try writeCopy(of: id, as: version)
    }

    /// Folders whose project file cannot be read.
    func unreadableFolders() -> [URL] {
        let folders = (try? fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil)) ?? []
        return folders.filter { folder in
            guard let id = UUID(uuidString: folder.lastPathComponent),
                  fileManager.fileExists(atPath: projectFileURL(for: id).path) else { return false }
            return (try? load(id: id)) == nil
        }
    }

    /// Removes the projects that cannot be read, with their media. Returns
    /// how many were removed.
    @discardableResult
    func deleteUnreadable() -> Int {
        var removed = 0
        for folder in unreadableFolders() where (try? fileManager.removeItem(at: folder)) != nil {
            removed += 1
        }
        refresh()
        return removed
    }

    /// Bytes used by every project, media included.
    func projectsSizeBytes() -> Int64 {
        guard let walker = fileManager.enumerator(at: rootURL, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in walker {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    func delete(id: UUID) throws {
        let folder = directory(for: id)
        if fileManager.fileExists(atPath: folder.path) {
            try fileManager.removeItem(at: folder)
        }
        summaries.removeAll { $0.id == id }
    }

    func noteThumbnailChanged() {
        thumbnailVersion += 1
    }

    // MARK: Helpers

    static func cleanName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled project" : String(trimmed.prefix(80))
    }
}
