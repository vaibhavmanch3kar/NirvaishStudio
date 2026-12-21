import XCTest
@testable import NirvaishStudio

@MainActor
final class ProjectStoreTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("store-tests-\(UUID().uuidString)", isDirectory: true)
        store = ProjectStore(rootURL: root)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testCreateSaveAndReload() throws {
        var project = try store.create(name: "  Jewellery reel  ", canvas: .portrait9x16, frameRate: 30)
        XCTAssertEqual(project.name, "Jewellery reel")
        XCTAssertEqual(store.summaries.count, 1)

        let media = MediaItem(
            id: UUID(), fileName: "x.mov", originalName: "X",
            duration: MediaTime(seconds: 5), pixelWidth: 1080, pixelHeight: 1920, hasAudio: true
        )
        project.media = [media]
        try TimelineEditor.append(TimelineEditor.makeClip(for: media), to: &project.timeline)
        try TimelineEditor.split(at: MediaTime(seconds: 2), in: &project.timeline)
        try store.save(project)

        // A fresh store reads everything back from disk.
        let reopened = ProjectStore(rootURL: root)
        XCTAssertEqual(reopened.summaries.count, 1)
        XCTAssertEqual(reopened.summaries.first?.clipCount, 2)
        let loaded = try reopened.load(id: project.id)
        XCTAssertEqual(loaded.timeline, project.timeline)
        XCTAssertEqual(loaded.media, project.media)
        XCTAssertEqual(loaded.canvas, .portrait9x16)
        XCTAssertEqual(loaded.formatVersion, Project.currentFormatVersion)
    }

    func testEmptyNameGetsDefault() throws {
        let project = try store.create(name: "   ", canvas: .square1x1, frameRate: 24)
        XCTAssertEqual(project.name, "Untitled project")
    }

    func testRename() throws {
        let project = try store.create(name: "Old", canvas: .landscape16x9, frameRate: 30)
        try store.rename(id: project.id, to: "New")
        XCTAssertEqual(try store.load(id: project.id).name, "New")
        XCTAssertEqual(store.summaries.first?.name, "New")
    }

    func testDuplicateCopiesMediaAndGetsNewIdentity() throws {
        let project = try store.create(name: "Original", canvas: .landscape16x9, frameRate: 30)
        let mediaFile = store.mediaDirectory(for: project.id).appendingPathComponent("clip.mov")
        try Data([1, 2, 3]).write(to: mediaFile)

        let copy = try store.duplicate(id: project.id)
        XCTAssertNotEqual(copy.id, project.id)
        XCTAssertEqual(copy.name, "Original copy")
        XCTAssertEqual(store.summaries.count, 2)
        let copiedFile = store.mediaDirectory(for: copy.id).appendingPathComponent("clip.mov")
        XCTAssertEqual(try Data(contentsOf: copiedFile), Data([1, 2, 3]))
        // The copy on disk carries its own id, not the original's.
        XCTAssertEqual(try store.load(id: copy.id).id, copy.id)
    }

    func testDeleteRemovesFolder() throws {
        let project = try store.create(name: "Gone", canvas: .landscape16x9, frameRate: 30)
        try store.delete(id: project.id)
        XCTAssertTrue(store.summaries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory(for: project.id).path))
        XCTAssertThrowsError(try store.load(id: project.id)) {
            XCTAssertEqual($0 as? ProjectStoreError, .notFound)
        }
    }

    func testNewerFormatIsRefusedNotMisread() throws {
        let project = try store.create(name: "Future", canvas: .landscape16x9, frameRate: 30)
        let file = store.directory(for: project.id).appendingPathComponent("project.json")
        let text = try String(contentsOf: file, encoding: .utf8)
            .replacingOccurrences(
                of: "\"formatVersion\" : \(Project.currentFormatVersion)",
                with: "\"formatVersion\" : 99"
            )
        try text.write(to: file, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try store.load(id: project.id)) {
            XCTAssertEqual($0 as? ProjectStoreError, .newerFormat(99))
        }
        store.refresh()
        XCTAssertTrue(store.summaries.isEmpty)
        XCTAssertEqual(store.unreadableCount, 1)
    }

    func testCorruptFileIsReported() throws {
        let project = try store.create(name: "Broken", canvas: .landscape16x9, frameRate: 30)
        let file = store.directory(for: project.id).appendingPathComponent("project.json")
        try Data("not json".utf8).write(to: file)
        XCTAssertThrowsError(try store.load(id: project.id))
        store.refresh()
        XCTAssertEqual(store.unreadableCount, 1)
    }
}
