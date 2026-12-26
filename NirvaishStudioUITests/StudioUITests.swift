import XCTest

/// Launches the real app in a simulator and uses it the way a person would.
///
/// The app is started with "-uiTesting", which gives it an empty store of its
/// own, and usually "-uiTestSeed", which makes a project called Demo out of
/// generated media: two three-second videos, a Marathi title, a picture and
/// a tone. The system photo and file pickers are not driven by these tests.
class StudioUITestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func launch(seed: Bool = true, keep: Bool = false, extra: [String] = []) {
        var arguments = ["-uiTesting"]
        if seed { arguments.append("-uiTestSeed") }
        if keep { arguments.append("-uiTestKeep") }
        app.launchArguments = arguments + extra
        app.launch()
    }

    /// Any element with this identifier, whatever kind it is.
    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func all(_ identifier: String) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: identifier)
    }

    func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    func require(_ identifier: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(identifier)
        XCTAssertTrue(found.waitForExistence(timeout: timeout), "\(identifier) did not appear", file: file, line: line)
        return found
    }

    /// Opens the seeded project and waits for its clips.
    func openDemo(file: StaticString = #filePath, line: UInt = #line) {
        let card = element("home.project.Demo")
        // The first video a fresh simulator encodes can take minutes.
        if !card.waitForExistence(timeout: 420) {
            let failed = element("home.project.Seed failed").exists
            XCTFail(failed ? "the app could not make its demo project" : "the demo project never appeared", file: file, line: line)
            return
        }
        card.tap()
        require("editor.playPause", timeout: 30, file: file, line: line)
        XCTAssertTrue(all("editor.clip").firstMatch.waitForExistence(timeout: 30), "no clips in the editor", file: file, line: line)
    }

    /// The whole screen, in the points that element positions are given in.
    /// On an iPhone whose screen size is newer than the Xcode the app was
    /// built with, the app is shown slightly enlarged: positions are then in
    /// screen points while the app still reports its own, smaller, size. The
    /// size of a screenshot is always the real screen.
    var screenBounds: CGRect {
        var size = XCUIScreen.main.screenshot().image.size
        let reported = app.frame.size
        if (reported.width > reported.height) != (size.width > size.height) {
            size = CGSize(width: size.height, height: size.width)
        }
        return CGRect(origin: .zero, size: size).union(app.frame)
    }

    /// Taps a tool in the row under the timeline, scrolling the row first if
    /// the tool is off the edge of the screen.
    func tapTool(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        scrollToolOntoScreen(identifier, file: file, line: line)
        element(identifier).tap()
    }

    func scrollToolOntoScreen(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let tool = element(identifier)
        XCTAssertTrue(tool.waitForExistence(timeout: 10), "\(identifier) is missing", file: file, line: line)
        // In landscape the tools for the selected item are a row of their own.
        let selectionRow = element("editor.tools.selection")
        let row = StudioUITestCase.selectionTools.contains(identifier) && selectionRow.exists
            ? selectionRow : element("editor.tools")
        // Compared by position: asking whether an off-screen button can be
        // tapped is itself reported as a failure.
        let screen = screenBounds
        var tries = 0
        while row.exists && (tool.frame.minX < screen.minX || tool.frame.maxX > screen.maxX) && tries < 6 {
            if tool.frame.midX > screen.midX {
                row.swipeLeft()
            } else {
                row.swipeRight()
            }
            tries += 1
        }
    }

    static let mainTools = [
        "editor.tool.add", "editor.tool.text", "editor.tool.voice", "editor.tool.split", "editor.tool.delete",
    ]
    static let selectionTools = [
        "editor.tool.adjust", "editor.tool.panZoom", "editor.tool.sound", "editor.tool.duplicate",
        "editor.tool.moveEarlier", "editor.tool.moveLater",
    ]

    /// Fails for every tool that is not wholly on the screen as it stands,
    /// without any scrolling.
    func assertEveryToolIsOnScreen(_ when: String, file: StaticString = #filePath, line: UInt = #line) {
        let screen = screenBounds
        for identifier in StudioUITestCase.mainTools + StudioUITestCase.selectionTools {
            let tool = element(identifier)
            guard tool.exists else {
                XCTFail("\(identifier) is missing \(when)", file: file, line: line)
                continue
            }
            XCTAssertTrue(
                screen.contains(tool.frame),
                "\(identifier) is off the screen \(when): \(tool.frame) in \(screen)",
                file: file, line: line
            )
        }
    }

    func timecode() -> String {
        element("editor.timecode").label
    }

    /// Waits until `condition` holds, checking a few times a second.
    func wait(_ what: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(condition(), what, file: file, line: line)
    }

    /// Selects the first clip and opens Pan & Zoom for it.
    func openPanZoom(clip index: Int = 0, file: StaticString = #filePath, line: UInt = #line) {
        // Tapping a clip that is already selected would let go of it.
        let clip = all("editor.clip").element(boundBy: index)
        if !clip.isSelected { clip.tap() }
        require("editor.clip.mute", file: file, line: line)
        tapTool("editor.tool.panZoom", file: file, line: line)
        require("panZoom.apply", file: file, line: line)
    }

    /// The zoom, in percent, that a Pan & Zoom position shows
    /// ("panZoom.start" or "panZoom.end").
    func panZoomPercent(_ identifier: String) -> Int {
        let value = (element(identifier).value as? String) ?? ""
        return Int(value.filter(\.isNumber)) ?? -1
    }

    var panZoomIsLinked: Bool {
        ((element("panZoom.link").value as? String) ?? "").hasPrefix("Linked")
    }

    /// Brings a control of the Pan & Zoom panel's extra section into reach.
    @discardableResult
    func showInPanZoomPanel(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = require(identifier, file: file, line: line)
        let scroller = element("panZoom.more.scroll")
        for _ in 0..<6 where !found.isHittable {
            guard scroller.exists else { break }
            scroller.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(found.isHittable, "\(identifier) cannot be reached", file: file, line: line)
        return found
    }

    /// Chooses an entry of the menu that `identifier` opens.
    func chooseFromMenu(_ identifier: String, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        element(identifier).tap()
        let entry = app.buttons[title].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "\(title) is not in the menu", file: file, line: line)
        entry.tap()
    }

    /// Drags the timeline so the playhead moves about `seconds` forward.
    /// A slow drag with a hold at the end, so the timeline does not coast.
    func scrubForward(seconds: Double) {
        let timeline = element("editor.timeline")
        let start = timeline.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5))
        // One second is 60 points at the starting zoom.
        let end = start.withOffset(CGVector(dx: -60 * seconds, dy: 0))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
        Thread.sleep(forTimeInterval: 0.5)
    }
}

// MARK: Layout on every screen size

/// Run on a small, a standard and a large iPhone.
final class LayoutTests: StudioUITestCase {
    func testPanZoomPanelInPortraitAndLandscape() {
        launch(extra: ["-uiTestPattern"])
        openDemo()
        openPanZoom()
        let controls = [
            "panZoom.cancel", "panZoom.reset", "panZoom.apply", "panZoom.start", "panZoom.end",
            "panZoom.link", "panZoom.more", "panZoom.zoom", "panZoom.surface",
        ]
        func assertControls(_ when: String) {
            let screen = screenBounds
            for identifier in controls {
                let control = require(identifier)
                XCTAssertTrue(screen.contains(control.frame), "\(identifier) is off the screen \(when): \(control.frame) in \(screen)")
            }
            for identifier in ["panZoom.cancel", "panZoom.apply", "panZoom.start", "panZoom.end", "panZoom.link", "panZoom.more"] {
                let frame = element(identifier).frame
                XCTAssertGreaterThanOrEqual(frame.height, 43, "\(identifier) is too short to tap \(when)")
            }
            XCTAssertTrue(element("editor.timeline").exists, "the timeline should stay in view \(when)")
            XCTAssertTrue(element("editor.playPause").isHittable, "Play should stay in reach \(when)")
        }
        assertControls("in portrait")
        XCTAssertGreaterThan(element("panZoom.surface").frame.height, 80, "the video should keep room in portrait")
        snap("07-panzoom-portrait")

        element("panZoom.more").tap()
        require("panZoom.zoom.slider")
        XCTAssertTrue(screenBounds.contains(element("panZoom.apply").frame))
        snap("08-panzoom-portrait-more")
        element("panZoom.more").tap()

        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        assertControls("in landscape")
        snap("09-panzoom-landscape")
        element("panZoom.more").tap()
        require("panZoom.zoom.slider")
        snap("10-panzoom-landscape-more")

        element("panZoom.apply").tap()
        wait("the panel should close") { !self.element("panZoom.apply").exists }
        require("editor.tool.add")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)
    }

    func testScreensInPortraitAndLandscape() {
        launch()
        XCTAssertTrue(element("home.newProject").waitForExistence(timeout: 30))
        openDemo()
        snap("01-editor-portrait")
        assertEveryToolIsOnScreen("in portrait")

        for identifier in ["editor.playPause", "editor.export", "editor.tool.add", "editor.undo"] {
            XCTAssertTrue(element(identifier).isHittable, "\(identifier) cannot be tapped in portrait")
        }
        XCTAssertTrue(element("editor.timeline").exists)

        // Selecting a clip brings up its volume row.
        all("editor.clip").firstMatch.tap()
        require("editor.clip.mute")
        XCTAssertTrue(element("editor.tool.adjust").isEnabled)
        snap("02-editor-clip-selected")

        tapTool("editor.tool.adjust")
        require("clipTools.done")
        snap("03-adjust-sheet")
        element("clipTools.done").tap()

        element("editor.export").tap()
        require("export.start")
        snap("04-export-sheet")
        element("export.close").tap()

        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        snap("05-editor-landscape")
        assertEveryToolIsOnScreen("in landscape")
        for identifier in ["editor.playPause", "editor.tool.add"] {
            XCTAssertTrue(element(identifier).isHittable, "\(identifier) cannot be tapped in landscape")
        }
        XCTAssertTrue(element("editor.export").exists, "Export is missing in landscape")
        XCTAssertTrue(element("editor.timeline").exists, "the timeline is missing in landscape")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        require("home.project.Demo")
        snap("06-home")
    }

    func testLargeTextAndLightTheme() {
        launch(extra: [
            "-appearance", "light",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ])
        XCTAssertTrue(element("home.newProject").waitForExistence(timeout: 30))
        element("home.newProject").tap()
        require("newProject.create")
        snap("07-new-project-large-text")
        app.buttons["Cancel"].tap()

        element("home.settings").tap()
        require("settings.clearExports")
        snap("08-settings-large-text")
        app.buttons["Done"].tap()

        openDemo()
        snap("09-editor-large-text")
        for identifier in ["editor.playPause", "editor.export", "editor.tool.add"] {
            XCTAssertTrue(element(identifier).isHittable, "\(identifier) cannot be tapped with large text")
        }
        // With large text the tools are one scrolling row: the last tool has
        // to come onto the screen when the row is scrolled.
        scrollToolOntoScreen("editor.tool.moveLater")
        XCTAssertTrue(
            screenBounds.contains(element("editor.tool.moveLater").frame),
            "the last tool cannot be scrolled onto the screen with large text"
        )
        snap("09b-editor-large-text-tools-scrolled")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        require("home.project.Demo")
        snap("10-home-large-text-light")
    }
}

// MARK: Using the editor

/// Run on a standard iPhone.
final class EditorFlowTests: StudioUITestCase {
    func testCreateRenameAndDeleteAProject() {
        launch(seed: false)
        require("home.empty.newProject", timeout: 30)
        snap("20-home-empty")
        element("home.empty.newProject").tap()
        let name = require("newProject.name")
        name.tap()
        app.typeText("My film")
        element("newProject.create").tap()

        // A new project opens straight into the empty editor.
        require("editor.empty.add")
        snap("21-editor-empty")
        // With nothing to export, Export must do nothing.
        element("editor.export").tap()
        XCTAssertFalse(element("export.start").waitForExistence(timeout: 2), "Export opened with no video in the project")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let card = require("home.project.My film")
        card.press(forDuration: 1.2)
        app.buttons["Rename"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(" 2")
        app.alerts.buttons["Save"].tap()
        let renamed = require("home.project.My film 2")

        renamed.press(forDuration: 1.2)
        app.buttons["Duplicate"].tap()
        wait("the copy should appear") { self.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.project.'")).count == 2 }

        renamed.press(forDuration: 1.2)
        app.buttons["Delete"].tap()
        let confirm = app.buttons["Delete \"My film 2\""]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        wait("only the copy should be left") { self.app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.project.'")).count == 1 }
        XCTAssertFalse(element("home.project.My film 2").exists)
    }

    func testScrubSplitUndoRedoAndDelete() {
        launch()
        openDemo()
        XCTAssertEqual(all("editor.clip").count, 2)
        let atStart = timecode()

        scrubForward(seconds: 1.2)
        XCTAssertNotEqual(timecode(), atStart, "dragging the timeline should move the playhead")

        tapTool("editor.tool.split")
        XCTAssertFalse(app.alerts.firstMatch.exists, "splitting inside a clip should not complain")
        wait("the clip should be cut in two") { self.all("editor.clip").count == 3 }
        snap("22-after-split")

        element("editor.undo").tap()
        wait("Undo should join it again") { self.all("editor.clip").count == 2 }
        element("editor.redo").tap()
        wait("Redo should cut it again") { self.all("editor.clip").count == 3 }

        all("editor.clip").firstMatch.tap()
        XCTAssertTrue(element("editor.tool.delete").isEnabled)
        tapTool("editor.tool.duplicate")
        wait("Duplicate should add a clip") { self.all("editor.clip").count == 4 }
        tapTool("editor.tool.delete")
        wait("Delete should remove one") { self.all("editor.clip").count == 3 }

        // Undo many times, quickly, then redo everything.
        for _ in 0..<3 where element("editor.undo").isEnabled {
            element("editor.undo").tap()
        }
        wait("three undos should lead back to the start") { self.all("editor.clip").count == 2 }
        XCTAssertFalse(element("editor.undo").isEnabled)
        for _ in 0..<3 {
            element("editor.redo").tap()
        }
        wait("three redos should bring the edits back") { self.all("editor.clip").count == 3 }
    }

    func testTrimAClipByDraggingItsEnd() {
        launch()
        openDemo()
        let before = timecode()
        let clip = all("editor.clip").firstMatch
        clip.tap()
        require("editor.clip.mute")

        // The yellow handle sits just inside the clip's right edge.
        let handle = clip.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -9, dy: 0))
        let target = handle.withOffset(CGVector(dx: -90, dy: 0))
        handle.press(forDuration: 0.2, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.3)

        wait("the video should be shorter after the trim") { self.timecode() != before }
        snap("23-after-trim")
        element("editor.undo").tap()
        wait("Undo should give the length back") { self.timecode() == before }
    }

    func testSetATransitionByTappingTheJoin() {
        launch()
        openDemo()
        require("editor.ruler")
        // Brings the join between the two clips towards the middle.
        scrubForward(seconds: 1.2)
        let join = require("editor.join")
        XCTAssertEqual(all("editor.join").count, 1, "two clips have one join")
        XCTAssertEqual(join.label, "Add a transition")
        XCTAssertTrue(screenBounds.contains(join.frame), "the join button is off the screen: \(join.frame)")
        snap("40-timeline-ruler-and-join")

        join.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let wipe = require("transition.kind.wipe")
        XCTAssertFalse(element("transition.duration").exists, "no length to set before a kind is chosen")
        wipe.tap()
        reveal("transition.duration")
        // One join only, so there is nothing to copy it to.
        XCTAssertFalse(element("transition.applyAll").exists)
        snap("41-transition-sheet")
        element("transition.done").tap()

        wait("the join should show its transition") { self.element("editor.join").label.hasPrefix("Transition:") }
        snap("42-join-with-transition")
        element("editor.undo").tap()
        wait("Undo should take the transition away") { self.element("editor.join").label == "Add a transition" }
    }

    /// Opens a row's menu and picks one of its switches.
    private func switchRow(_ key: String, _ item: String, file: StaticString = #filePath, line: UInt = #line) {
        let header = require("editor.row.\(key)", file: file, line: line)
        header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let choice = app.buttons[item]
        XCTAssertTrue(choice.waitForExistence(timeout: 10), "\(item) is not in the row's menu", file: file, line: line)
        choice.tap()
    }

    func testLockMuteAndHideRows() {
        launch()
        openDemo()
        // The demo has two layer rows, the main row and one sound row.
        for key in ["overlay-1", "overlay-0", "main", "audio-0"] {
            let header = require("editor.row.\(key)")
            XCTAssertTrue(header.label.hasSuffix("nothing switched on"), "\(key) starts as: \(header.label)")
            XCTAssertTrue(screenBounds.contains(header.frame), "\(key) button is off the screen: \(header.frame)")
        }
        // The title shows from 0.5 s to 3.5 s and the picture from 1 s to 4 s.
        // A drag is only roughly as long as asked, so aim for the middle of
        // the time they share, not just past its start (run 51120192238
        // aimed at 1.2 s and did not find both).
        scrubForward(seconds: 2)
        wait("the preview should settle on both layers") { self.all("editor.preview.overlay").count == 2 }
        XCTAssertEqual(
            all("editor.preview.overlay").count, 2,
            "touch areas on the preview with the playhead at \(timecode())"
        )
        XCTAssertEqual(all("editor.join").count, 1)

        // Hide the title's row: it leaves the picture.
        switchRow("overlay-0", "Hide row")
        wait("the row should say it is hidden") { self.element("editor.row.overlay-0").label.contains("hidden") }
        wait("a hidden title has no place on the preview") { self.all("editor.preview.overlay").count == 1 }

        // Mute the sound row. A layer row of titles has no sound to mute.
        switchRow("audio-0", "Mute row")
        wait("the row should say it is muted") { self.element("editor.row.audio-0").label.contains("muted") }

        // Lock the main row: no transition button, and clips cannot be picked.
        switchRow("main", "Lock row")
        wait("the row should say it is locked") { self.element("editor.row.main").label.contains("locked") }
        wait("a locked row offers no transition button") { self.all("editor.join").count == 0 }
        let clip = all("editor.clip").element(boundBy: 0)
        clip.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertFalse(clip.isSelected, "a clip on a locked row was selected")
        snap("60-rows-hidden-muted-locked")

        // The export says what it will leave out.
        element("editor.export").tap()
        let note = reveal("export.leftOut")
        XCTAssertTrue(note.label.contains("1 row is hidden and 1 row is muted"), "the note says: \(note.label)")
        snap("61-export-says-what-is-left-out")
        element("export.close").tap()

        // Unlock, and the row works again.
        switchRow("main", "Unlock row")
        wait("the transition button should come back") { self.all("editor.join").count == 1 }
        // Each switch was one step: undo the unlock, the lock, the mute and the hide.
        for _ in 0..<4 { element("editor.undo").tap() }
        wait("Undo should show the title again") { self.all("editor.preview.overlay").count == 2 }
        XCTAssertTrue(element("editor.row.audio-0").label.hasSuffix("nothing switched on"))
    }

    func testPlaybackMovesThePlayhead() {
        launch()
        openDemo()
        let before = timecode()
        let button = element("editor.playPause")
        button.tap()
        wait("the button should turn into Pause") { button.label == "Pause" }
        wait("the playhead should move while playing", timeout: 15) { self.timecode() != before }
        button.tap()
        wait("the button should turn back into Play") { button.label == "Play" }
    }

    func testTappingAClipWhileItPlaysStopsThere() {
        launch()
        openDemo()
        let button = element("editor.playPause")
        let clip = all("editor.clip").firstMatch
        // At the start the first clip begins under the playhead, so a point
        // a little to its right stays on a clip for as long as the video
        // plays. Worked out now, so the tap itself is quick.
        let frame = clip.frame
        XCTAssertTrue(screenBounds.contains(CGPoint(x: frame.minX + 20, y: frame.midY)), "the playhead should be on the screen")
        let ahead = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX + 20, dy: frame.midY))
        XCTAssertFalse(clip.isSelected, "nothing should be selected yet")

        button.tap()
        wait("the button should turn into Pause") { button.label == "Pause" }
        ahead.tap()
        wait("a tap on a clip should stop the video") { button.label == "Play" }
        require("editor.clip.mute")
        // It stopped because of the tap, not because the video ran out.
        let parts = timecode().replacingOccurrences(of: "Position ", with: "").components(separatedBy: " of ")
        XCTAssertEqual(parts.count, 2)
        XCTAssertNotEqual(parts.first, parts.last, "the video played to its end before the tap")
        let stopped = timecode()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(timecode(), stopped, "the playhead should stay where it was stopped")
        XCTAssertEqual(button.label, "Play")
        snap("68-stopped-by-a-tap")
    }

    func testAddATitleAndAnimateIt() {
        launch()
        openDemo()
        XCTAssertEqual(all("editor.overlayItem").count, 2)

        tapTool("editor.tool.text")
        let field = require("overlay.text.field")
        field.tap()
        app.typeText(" hello")
        snap("24-text-sheet")
        element("overlay.done").tap()

        wait("the title should be on the timeline") { self.all("editor.overlayItem").count == 3 }
        // The new title stays selected, so its controls are showing.
        let keyframes = require("editor.overlay.keyframes")
        XCTAssertTrue(element("editor.preview.overlay").exists, "the title should be drawn on the preview")
        keyframes.tap()
        let add = app.buttons["Add a keyframe here"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        wait("the title should have one keyframe") { keyframes.label.contains("1 keyframe") }
        snap("25-title-with-keyframe")

        tapTool("editor.tool.delete")
        wait("Delete should remove the title") { self.all("editor.overlayItem").count == 2 }
    }

    func testAdjustSheetChangesTheSpeed() {
        launch()
        openDemo()
        let before = timecode()
        all("editor.clip").firstMatch.tap()
        tapTool("editor.tool.adjust")
        let faster = require("clipTools.speed.2.0")
        faster.tap()
        snap("26-adjust-speed")
        element("clipTools.done").tap()
        wait("a clip at double speed should make the video shorter") { self.timecode() != before }
    }

    /// Scrolls a sheet until the control is on screen, and returns it.
    @discardableResult
    func reveal(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(identifier)
        let screen = screenBounds
        for _ in 0..<8 {
            if found.exists, found.frame.height > 0, screen.contains(found.frame),
               found.frame.maxY < screen.maxY - 40 {
                return found
            }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            Thread.sleep(forTimeInterval: 0.4)
        }
        XCTAssertTrue(found.exists, "\(identifier) could not be scrolled onto the screen", file: file, line: line)
        return found
    }

    func testTheLandscapeWorkspace() {
        launch()
        openDemo()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        defer { XCUIDevice.shared.orientation = .portrait }

        // Back, play, undo and the panel switches sit in a strip at the side.
        for identifier in ["editor.back", "editor.playPause", "editor.panel.toggle", "editor.preview.full", "editor.export"] {
            XCTAssertTrue(require(identifier).isHittable, "\(identifier) cannot be tapped in the workspace")
        }
        // The timeline runs the whole width under the video and the tools.
        let timeline = element("editor.timeline").frame
        XCTAssertGreaterThan(timeline.width, screenBounds.width * 0.7, "the timeline should span the workspace")
        XCTAssertGreaterThan(timeline.minY, element("editor.tool.add").frame.minY, "the timeline should sit under the tools")

        // A tool still works from here.
        all("editor.clip").firstMatch.tap()
        require("editor.clip.mute")
        snap("50-workspace-clip-selected")

        // Hiding the tools gives their room to the video.
        element("editor.panel.toggle").tap()
        wait("the tools should hide") { !self.element("editor.tool.add").exists }
        XCTAssertTrue(element("editor.timeline").exists)
        snap("51-workspace-tools-hidden")
        element("editor.panel.toggle").tap()
        require("editor.tool.add")

        // The preview on the whole screen: no timeline, and Play still there.
        element("editor.preview.full").tap()
        wait("the timeline should hide") { !self.element("editor.timeline").exists }
        XCTAssertTrue(element("editor.playPause").isHittable)
        snap("52-workspace-preview-only")
        element("editor.preview.full").tap()
        require("editor.timeline")

        element("editor.back").tap()
        require("home.project.Demo")
    }

    func testCutAwayWhatComesBeforeThePlayhead() {
        launch()
        openDemo()
        XCTAssertEqual(all("editor.clip").count, 2)
        XCTAssertTrue(timecode().hasSuffix("of 0:06"), "the demo should be six seconds long: \(timecode())")
        scrubForward(seconds: 1)
        all("editor.clip").firstMatch.tap()
        let cut = require("editor.clip.cut")
        XCTAssertTrue(cut.isEnabled, "the playhead is on the clip, so it can be cut there")
        XCTAssertTrue(screenBounds.contains(cut.frame), "the cut menu is off the screen: \(cut.frame) in \(screenBounds)")
        // Tapped by position: on the newest iPhone the test tool believes the
        // screen is narrower than it is, and refuses to tap near its edge.
        cut.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        snap("53-cut-at-playhead-menu")
        app.buttons["Remove what comes before the playhead"].tap()

        // Still two clips, but the first is a second shorter.
        wait("the video should be a second shorter") { self.timecode().hasSuffix("of 0:05") }
        XCTAssertEqual(all("editor.clip").count, 2)
        XCTAssertTrue(element("editor.undo").isEnabled)
        snap("54-after-cutting-before-playhead")
        element("editor.undo").tap()
        wait("Undo should bring the start back") { self.all("editor.clip").count == 2 && self.element("editor.redo").isEnabled }
    }

    func testHoldAFrameAsAStill() {
        launch()
        openDemo()
        XCTAssertEqual(all("editor.clip").count, 2)
        let before = timecode()
        scrubForward(seconds: 1)
        all("editor.clip").firstMatch.tap()
        tapTool("editor.tool.adjust")
        require("clipTools.done")
        let hold = reveal("clipTools.freeze")
        XCTAssertTrue(hold.isEnabled, "the playhead is on the clip, so its frame can be held")
        snap("40-adjust-backwards-and-still")
        hold.tap()

        // The clip is cut in two around a new still.
        wait("a still should be added and the clip cut around it") { self.all("editor.clip").count == 4 }
        let still = app.descendants(matching: .any).matching(identifier: "editor.clip")
            .matching(NSPredicate(format: "label BEGINSWITH 'Still frame'"))
        XCTAssertEqual(still.count, 1, "one of the clips should be the still")
        XCTAssertNotEqual(timecode(), before, "the video should be two seconds longer")
        snap("41-still-frame-on-timeline")

        element("editor.undo").tap()
        wait("Undo should take the still away again") { self.all("editor.clip").count == 2 }
    }

    func testChangeTheSpeedAcrossAClip() {
        launch()
        openDemo()
        let before = timecode()
        let clip = all("editor.clip").firstMatch
        clip.tap()
        tapTool("editor.tool.adjust")
        require("clipTools.ramp.speedUp").tap()
        // A slider for each of the five points appears.
        reveal("clipTools.ramp.point.0")
        snap("42-speed-ramp")
        XCTAssertFalse(element("clipTools.speed").exists, "the single speed slider gives way to the five points")
        element("clipTools.done").tap()
        // The length on screen is shown to the second, too coarse to see
        // this change; the exported length is checked by the export tests.
        _ = before
        wait("the clip should say that its speed changes") { clip.label.contains("changing speed") }
    }

    func testPlayAClipBackwards() {
        launch()
        openDemo()
        let clip = all("editor.clip").firstMatch
        XCTAssertFalse(clip.label.contains("backwards"))
        clip.tap()
        tapTool("editor.tool.adjust")
        require("clipTools.done")
        reveal("clipTools.reverse").tap()
        // A backwards copy of the clip is written, which takes a moment.
        wait("the clip should be turned round", timeout: 240) {
            self.all("editor.clip").firstMatch.label.contains("playing backwards")
        }
        XCTAssertFalse(element("editor.importing").exists)
        XCTAssertEqual(all("editor.clip").count, 2)
        snap("43-clip-playing-backwards")

        // It still plays.
        let start = timecode()
        element("editor.playPause").tap()
        wait("the backwards clip should play") { self.timecode() != start }
        element("editor.playPause").tap()
    }

    func testAVideoOnTopOfTheMainVideo() {
        launch(extra: ["-uiTestVideoOnTop"])
        openDemo()
        XCTAssertEqual(all("editor.overlayItem").count, 3, "the title, the picture and the video on top")
        scrubForward(seconds: 1)
        let item = app.descendants(matching: .any).matching(identifier: "editor.overlayItem")
            .matching(NSPredicate(format: "label BEGINSWITH 'Video on top'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the video on top should have a row on the timeline")
        item.tap()
        XCTAssertTrue(element("editor.preview.overlay").waitForExistence(timeout: 10), "it should be drawn on the preview")
        snap("44-video-on-top")

        require("editor.overlay.edit").tap()
        require("overlay.done")
        reveal("overlay.volume")
        snap("45-video-on-top-editor")
        XCTAssertFalse(element("overlay.text.field").exists)
        element("overlay.done").tap()

        tapTool("editor.tool.delete")
        wait("Delete should remove the video on top") { self.all("editor.overlayItem").count == 2 }
    }

    func testAudioControls() {
        launch()
        openDemo()
        let audio = require("editor.audioItem")
        audio.tap()
        let mute = require("editor.audio.mute")
        XCTAssertEqual(mute.label, "Mute audio")
        XCTAssertTrue(element("editor.audio.volume").exists)
        XCTAssertTrue(element("editor.audio.fadeIn").exists)
        XCTAssertTrue(element("editor.audio.ducking").exists)
        snap("27-audio-selected")
        mute.tap()
        wait("the button should offer to unmute") { mute.label == "Unmute audio" }
        element("editor.undo").tap()
        wait("Undo should unmute") { mute.label == "Mute audio" }
    }

    func testEditsAreStillThereAfterTheAppIsClosed() {
        launch()
        openDemo()
        scrubForward(seconds: 1.2)
        tapTool("editor.tool.split")
        wait("the clip should be cut in two") { self.all("editor.clip").count == 3 }
        let length = timecode()

        // No trip back to the home screen: the edit itself must have saved.
        app.terminate()
        launch(keep: true)
        openDemo()
        XCTAssertEqual(all("editor.clip").count, 3, "the split should have survived closing the app")
        XCTAssertEqual(all("editor.overlayItem").count, 2)
        XCTAssertEqual(all("editor.audioItem").count, 1)
        XCTAssertEqual(String(timecode().suffix(4)), String(length.suffix(4)))
    }

    func testExportAVideoThenCancelASecondExport() throws {
        launch()
        openDemo()
        element("editor.export").tap()
        require("export.start").tap()
        // Rendering six seconds at 1080p in a simulator on a build machine.
        require("export.savePhotos", timeout: 420)
        let size = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "1920 × 1080", "1920 × 1080")).firstMatch
        XCTAssertTrue(size.exists, "the finished file should be reported as 1920 × 1080")
        XCTAssertTrue(element("export.share").exists)
        // The app compares the finished file with what was asked for.
        XCTAssertFalse(element("export.differs").exists, "the finished file was reported as different from the settings")
        XCTAssertTrue(element("export.verified").exists, "the finished file should be reported as checked")
        snap("28-export-finished")

        app.buttons["Export again with other settings"].tap()
        require("export.start").tap()
        let cancel = element("export.cancel")
        guard cancel.waitForExistence(timeout: 3) else {
            throw XCTSkip("The second export finished before Cancel could be tapped.")
        }
        cancel.tap()
        guard element("export.start").waitForExistence(timeout: 20) else {
            if element("export.savePhotos").exists {
                throw XCTSkip("The second export finished before the cancel took effect.")
            }
            XCTFail("after Cancel the settings should come back")
            return
        }
        snap("29-export-cancelled")
        element("export.close").tap()
        XCTAssertTrue(element("editor.playPause").waitForExistence(timeout: 10))
    }

    func testRefusingTheMicrophoneIsExplained() throws {
        app.resetAuthorizationStatus(for: .microphone)
        launch()
        openDemo()
        tapTool("editor.tool.voice")

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let refuse = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Don'")).firstMatch
        guard refuse.waitForExistence(timeout: 15) else {
            throw XCTSkip("iOS did not ask for the microphone in this simulator.")
        }
        refuse.tap()

        let note = app.alerts["Please note"]
        XCTAssertTrue(note.waitForExistence(timeout: 10), "the app should say why it cannot record")
        let explains = note.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'microphone'")).firstMatch.exists
        XCTAssertTrue(explains, "the message should mention the microphone")
        snap("30-microphone-refused")
        note.buttons["OK"].tap()
        XCTAssertFalse(element("editor.recording").exists)
        XCTAssertEqual(all("editor.audioItem").count, 1, "nothing should have been recorded")
    }

    func testRecordingAVoiceOver() throws {
        app.resetAuthorizationStatus(for: .microphone)
        launch()
        openDemo()
        tapTool("editor.tool.voice")

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label == 'Allow' OR label == 'OK'")).firstMatch
        guard allow.waitForExistence(timeout: 15) else {
            throw XCTSkip("iOS did not ask for the microphone in this simulator.")
        }
        allow.tap()

        guard element("editor.recording").waitForExistence(timeout: 10) else {
            let note = app.alerts["Please note"]
            let reason = note.exists ? note.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ") : "no message"
            throw XCTSkip("Recording did not start on this machine: \(reason)")
        }
        XCTAssertFalse(element("editor.tool.split").isEnabled, "editing should be off while recording")
        snap("31-recording")
        Thread.sleep(forTimeInterval: 1.5)
        tapTool("editor.tool.voice")
        wait("the recording should land on the timeline", timeout: 15) { self.all("editor.audioItem").count == 2 }
        snap("32-after-recording")
    }
}

// MARK: Accessibility

/// Edit Doctor, MultiPublish and Private Studio, used the way a person would.
final class FlagshipUITests: StudioUITestCase {
    /// Scrolls a list until the element is on screen.
    private func bringIntoView(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(identifier)
        for _ in 0..<5 where !(found.exists && found.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(found.waitForExistence(timeout: 5), "\(identifier) did not appear", file: file, line: line)
        return found
    }

    func testEditDoctorFindsATitleNearTheEdgeAndMovesIt() {
        launch(extra: ["-uiTestEdgeTitle"])
        openDemo()
        require("editor.doctor").tap()
        // Reading the files of the demo project.
        let fix = require("doctor.fix.textOutsideSafeArea", timeout: 120)
        XCTAssertTrue(element("doctor.show.textOutsideSafeArea").exists)
        snap("60-edit-doctor-finding")

        fix.tap()
        wait("the finding should go once it is fixed") { !self.element("doctor.fix.textOutsideSafeArea").exists }
        XCTAssertTrue(element("doctor.note").exists, "the sheet should say that the fix was made")
        snap("61-edit-doctor-fixed")
        element("doctor.done").tap()

        // The fix is an ordinary edit, so Undo takes it back and Edit
        // Doctor finds the title again.
        let undo = require("editor.undo")
        XCTAssertTrue(undo.isEnabled, "the fix should be undoable")
        undo.tap()
        element("editor.doctor").tap()
        let show = require("doctor.show.textOutsideSafeArea", timeout: 120)

        // Show me closes the sheet and goes to where the title starts.
        show.tap()
        wait("the sheet should close") { !self.element("doctor.done").exists }
        wait("the playhead should have moved to the title, 3.5 seconds in") { !self.timecode().contains("Position 0:00") }
        snap("62-edit-doctor-show-me")
    }

    func testEditDoctorSaysWhenThereIsNothingToFix() {
        launch()
        openDemo()
        require("editor.doctor").tap()
        require("doctor.clear", timeout: 120)
        snap("63-edit-doctor-clear")
        element("doctor.done").tap()
        XCTAssertTrue(element("editor.playPause").waitForExistence(timeout: 10))
    }

    func testMakeVersionsForOtherPlatforms() {
        launch()
        let card = element("home.project.Demo")
        XCTAssertTrue(card.waitForExistence(timeout: 420), "the demo project never appeared")
        card.press(forDuration: 1.2)
        let menuItem = app.buttons["Versions for other platforms…"]
        XCTAssertTrue(menuItem.waitForExistence(timeout: 10))
        menuItem.tap()

        let make = require("multipublish.make")
        // With nothing chosen, Make must do nothing. This is checked by
        // tapping it: XCTest reported this dimmed toolbar button as enabled
        // (run 51512783172), as it does for the editor's Export button.
        make.tap()
        XCTAssertFalse(element("multipublish.made").waitForExistence(timeout: 2), "a version was made with nothing chosen")
        require("multipublish.target.reels").tap()
        require("multipublish.target.square").tap()
        XCTAssertTrue(make.isEnabled)
        snap("64-multipublish-choose")
        make.tap()
        require("multipublish.made", timeout: 30)
        XCTAssertEqual(all("multipublish.made").count, 2)
        snap("65-multipublish-made")
        element("multipublish.close").tap()

        let reel = require("home.project.Demo – Instagram Reel")
        XCTAssertTrue(element("home.project.Demo – Instagram square post").exists)
        XCTAssertTrue(element("home.project.Demo").exists, "the original should still be there")
        snap("66-home-with-versions")

        // The version opens as a project of its own, in the tall shape.
        reel.tap()
        require("editor.playPause", timeout: 30)
        XCTAssertTrue(all("editor.clip").firstMatch.waitForExistence(timeout: 30), "the version has no clips")
        snap("67-reel-version-in-editor")
    }

    func testPrivateStudioAndThePrivacyPolicy() {
        launch(seed: false)
        require("home.settings", timeout: 30).tap()
        bringIntoView("settings.privateStudio").tap()
        require("private.summary")
        XCTAssertTrue(element("private.statement.onPhone").exists)
        snap("68-private-studio")

        let microphone = bringIntoView("private.permission.microphone")
        let answers = ["Not asked yet", "Allowed", "Not allowed", "Restricted on this iPhone"]
        XCTAssertTrue(answers.contains { microphone.label.contains($0) }, "the microphone row should show iOS's answer, not: \(microphone.label)")
        snap("69-private-studio-permissions")
        _ = bringIntoView("private.projectsSize")

        app.navigationBars["Private Studio"].buttons.element(boundBy: 0).tap()
        bringIntoView("settings.privacyPolicy").tap()
        require("policy.collect")
        snap("70-privacy-policy")
    }
}

/// Apple's automated accessibility audit on each main screen. This is a
/// report, not a gate: every issue is printed and attached so it can be
/// read and judged, because the audit also flags things the app does not
/// control (system pickers, dimmed disabled buttons, file names).
final class AccessibilityAuditTests: StudioUITestCase {
    private var issues: [String] = []

    private func typeName(_ type: XCUIAccessibilityAuditType) -> String {
        let names: [(XCUIAccessibilityAuditType, String)] = [
            (.contrast, "contrast"),
            (.elementDetection, "element detection"),
            (.hitRegion, "hit region"),
            (.sufficientElementDescription, "description"),
            (.dynamicType, "dynamic type"),
            (.textClipped, "text clipped"),
            (.trait, "trait"),
        ]
        return names.first { type.contains($0.0) }?.1 ?? "other"
    }

    private func audit(_ screen: String) {
        screensAudited += 1
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element?.description ?? "no element"
                let line = "A11Y|\(screen)|\(self.typeName(issue.auditType))|\(issue.compactDescription)|\(element)"
                print(line)
                self.issues.append(line)
                return true
            }
        } catch {
            let line = "A11Y|\(screen)|audit did not run|\(error.localizedDescription)|"
            print(line)
            issues.append(line)
        }
    }

    private var screensAudited = 0

    func testAuditReportForTheMainScreens() {
        continueAfterFailure = true
        launch()
        XCTAssertTrue(element("home.newProject").waitForExistence(timeout: 30))
        let card = element("home.project.Demo")
        XCTAssertTrue(card.waitForExistence(timeout: 420))
        audit("home")

        // A tap sent straight after an audit can be lost: in run 51623254296
        // the event was sent and the sheet never opened, while the tests
        // that open this sheet without an audit before them all passed. This
        // test reports on accessibility; opening the sheet is tested in
        // LayoutTests and EditorFlowTests. So the tap is sent once more if
        // nothing opened.
        element("home.newProject").tap()
        if !element("newProject.create").waitForExistence(timeout: 5) {
            print("A11Y|home|note|the first tap after the audit opened nothing; tapped again|")
            element("home.newProject").tap()
        }
        require("newProject.create")
        audit("new project")
        app.buttons["Cancel"].tap()

        element("home.settings").tap()
        require("settings.clearExports")
        audit("settings")
        app.buttons["Done"].tap()

        openDemo()
        audit("editor")

        all("editor.clip").firstMatch.tap()
        require("editor.clip.mute")
        audit("editor, clip selected")

        tapTool("editor.tool.adjust")
        require("clipTools.done")
        audit("adjust clip")
        element("clipTools.done").tap()

        tapTool("editor.tool.panZoom")
        require("panZoom.apply")
        audit("pan and zoom")
        element("panZoom.cancel").tap()
        require("editor.tool.add")

        tapTool("editor.tool.text")
        require("overlay.done")
        audit("text")
        element("overlay.done").tap()

        element("editor.export").tap()
        require("export.start")
        audit("export")
        element("export.close").tap()

        let report = XCTAttachment(string: issues.isEmpty ? "No issues." : issues.joined(separator: "\n"))
        report.name = "accessibility-issues"
        report.lifetime = .keepAlways
        add(report)
        print("A11Y-TOTAL|\(issues.count)")
        XCTAssertEqual(screensAudited, 9, "every main screen should have been audited")
        XCTAssertFalse(issues.contains { $0.contains("audit did not run") }, "the audit should run on every screen")
    }
}

// MARK: Pan & Zoom

/// Uses Pan & Zoom the way a person would: pinching the preview, linking
/// and unlinking the positions, and editing one segment of a split clip.
/// The first demo clip is a patterned picture here, so the moves show.
final class PanZoomUITests: StudioUITestCase {
    func testPinchLinkUnlinkUndoApplyAndCancel() {
        launch(extra: ["-uiTestPattern"])
        openDemo()
        openPanZoom()
        XCTAssertEqual(panZoomPercent("panZoom.start"), 100)
        XCTAssertEqual(panZoomPercent("panZoom.end"), 100)
        XCTAssertTrue(panZoomIsLinked, "a clip starts with its positions linked")
        let atStart = timecode()
        snap("60-panzoom-open")

        // Pinching the preview enlarges the picture itself.
        let surface = require("panZoom.surface")
        surface.pinch(withScale: 2, velocity: 2)
        wait("pinching out should zoom in") { self.panZoomPercent("panZoom.start") > 120 }
        let linked = panZoomPercent("panZoom.start")
        XCTAssertEqual(panZoomPercent("panZoom.end"), linked, "linked positions share one framing")

        // Dragging moves it.
        let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
        let to = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.4))
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertEqual(panZoomPercent("panZoom.start"), linked, "a drag moves the picture without zooming it")
        snap("61-panzoom-linked-zoomed-and-moved")

        // Unlinked, the End position is set on its own, at the clip's last frame.
        element("panZoom.link").tap()
        wait("the link button should unlink") { !self.panZoomIsLinked }
        element("panZoom.end").tap()
        wait("choosing End should move the playhead to the end of the clip") { self.timecode() != atStart }
        surface.pinch(withScale: 1.6, velocity: 2)
        wait("pinching should zoom the End position") { self.panZoomPercent("panZoom.end") > linked + 10 }
        let end = panZoomPercent("panZoom.end")
        XCTAssertEqual(panZoomPercent("panZoom.start"), linked, "the Start position must not change")
        snap("62-panzoom-unlinked-end")

        element("panZoom.start").tap()
        wait("choosing Start should move the playhead back") { self.timecode() == atStart }

        // Undo and Redo work on the changes made in the panel.
        element("editor.undo").tap()
        wait("Undo should take back the last pinch") { self.panZoomPercent("panZoom.end") == linked }
        XCTAssertTrue(element("panZoom.apply").exists, "Undo must not close the panel")
        element("editor.redo").tap()
        wait("Redo should bring it back") { self.panZoomPercent("panZoom.end") == end }

        element("panZoom.apply").tap()
        wait("Apply should close the panel") { !self.element("panZoom.apply").exists }
        XCTAssertTrue(element("editor.undo").isEnabled, "the whole Pan & Zoom is one step to undo")

        // What was applied is there when the panel is opened again.
        tapTool("editor.tool.panZoom")
        require("panZoom.apply")
        XCTAssertEqual(panZoomPercent("panZoom.start"), linked)
        XCTAssertEqual(panZoomPercent("panZoom.end"), end)
        XCTAssertFalse(panZoomIsLinked)

        // Cancel throws away what was done since the panel opened.
        chooseFromMenu("panZoom.reset", "Reset everything")
        wait("Reset should put the picture back") { self.panZoomPercent("panZoom.start") == 100 && self.panZoomIsLinked }
        element("panZoom.cancel").tap()
        wait("Cancel should close the panel") { !self.element("panZoom.apply").exists }
        tapTool("editor.tool.panZoom")
        require("panZoom.apply")
        XCTAssertEqual(panZoomPercent("panZoom.start"), linked, "Cancel should have kept the applied framing")
        XCTAssertEqual(panZoomPercent("panZoom.end"), end)
        element("panZoom.cancel").tap()

        // Undo outside the panel takes the whole Pan & Zoom away.
        wait("the panel should close") { !self.element("panZoom.apply").exists }
        element("editor.undo").tap()
        tapTool("editor.tool.panZoom")
        require("panZoom.apply")
        XCTAssertEqual(panZoomPercent("panZoom.start"), 100)
        XCTAssertTrue(panZoomIsLinked)
        element("panZoom.cancel").tap()
    }

    func testAReadyMadeMoveThenSplitAndEditOneSegment() {
        launch(extra: ["-uiTestPattern"])
        openDemo()
        XCTAssertEqual(all("editor.clip").count, 2)
        openPanZoom()

        element("panZoom.more").tap()
        require("panZoom.presets")
        snap("63-panzoom-more")
        chooseFromMenu("panZoom.presets", "Centre zoom")
        wait("the ready-made move should set both positions") {
            self.panZoomPercent("panZoom.start") == 100 && self.panZoomPercent("panZoom.end") == 150
        }
        XCTAssertFalse(panZoomIsLinked)
        snap("64-panzoom-centre-zoom")
        element("panZoom.apply").tap()
        wait("Apply should close the panel") { !self.element("panZoom.apply").exists }

        // Cut the moving clip part-way through.
        scrubForward(seconds: 1.5)
        tapTool("editor.tool.split")
        wait("the clip should be cut in two") { self.all("editor.clip").count == 3 }

        // The second segment carries on from where the first leaves off.
        openPanZoom(clip: 1)
        let atCut = panZoomPercent("panZoom.start")
        XCTAssertGreaterThan(atCut, 105, "the second segment should start part-way through the zoom")
        XCTAssertLessThan(atCut, 145, "the second segment should start part-way through the zoom")
        XCTAssertEqual(panZoomPercent("panZoom.end"), 150)
        snap("65-panzoom-second-segment")

        // Changing it leaves the first segment alone.
        chooseFromMenu("panZoom.reset", "Reset everything")
        wait("Reset should still the second segment") { self.panZoomPercent("panZoom.start") == 100 && self.panZoomIsLinked }
        element("panZoom.apply").tap()
        wait("Apply should close the panel") { !self.element("panZoom.apply").exists }

        openPanZoom(clip: 0)
        XCTAssertEqual(panZoomPercent("panZoom.start"), 100)
        XCTAssertEqual(panZoomPercent("panZoom.end"), atCut, "the first segment keeps its part of the move")
        XCTAssertFalse(panZoomIsLinked)
        snap("66-panzoom-first-segment-unchanged")
        element("panZoom.cancel").tap()
    }

    func testAnExtraPositionAndThePace() {
        launch(extra: ["-uiTestPattern"])
        openDemo()
        openPanZoom()
        element("panZoom.more").tap()
        chooseFromMenu("panZoom.presets", "Centre zoom")
        wait("the ready-made move should be set") { self.panZoomPercent("panZoom.end") == 150 }

        // A position added part-way holds the framing the picture has there.
        scrubForward(seconds: 1.5)
        showInPanZoomPanel("panZoom.keyframe.add").tap()
        let added = require("panZoom.keyframe.0")
        XCTAssertFalse(app.alerts.firstMatch.exists, "adding a position inside the move should not complain")
        XCTAssertTrue(added.isSelected, "the new position should be the one on show")
        snap("67-panzoom-extra-position")

        showInPanZoomPanel("panZoom.keyframe.remove").tap()
        wait("Remove should take the position away") { !self.element("panZoom.keyframe.0").exists }

        element("panZoom.apply").tap()
        wait("Apply should close the panel") { !self.element("panZoom.apply").exists }
    }
}
