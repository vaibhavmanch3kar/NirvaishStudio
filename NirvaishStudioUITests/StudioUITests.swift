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
        "editor.tool.adjust", "editor.tool.sound", "editor.tool.duplicate", "editor.tool.moveEarlier", "editor.tool.moveLater",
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

        element("home.newProject").tap()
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
        XCTAssertEqual(screensAudited, 8, "every main screen should have been audited")
        XCTAssertFalse(issues.contains { $0.contains("audit did not run") }, "the audit should run on every screen")
    }
}
