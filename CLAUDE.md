# Nirvaish Studio: notes for the next session

Read `docs/STATUS.md` first. The full brief is `docs/MASTER_PROMPT.md`.

## Where things stand

- All five phases of the master prompt were written on Windows (2026-12-21 and 22) and pushed to the private repo `vaibhavmanch3kar/NirvaishStudio`. The GitHub Actions macOS build (Xcode 16.4) is the only compiler this project has seen. Latest run 50882362261 on bc5f3d5: 133 unit tests, 14 UI tests, layout tests on three iPhone sizes and an unsigned Release device build, all passing.
- The app is launched only by UI tests in a simulator (`NirvaishStudioUITests`). They start it with `-uiTesting -uiTestSeed`, which makes a demo project from generated media (`App/UITestSupport.swift`, DEBUG only) because the system pickers cannot be automated. **No person has used the app and it has never run on a real iPhone.**
- To see the app, push, then `gh run download <id>` and look at `test-artifacts/screenshots/{standard,small,large}`. `summary.txt` has the test counts, `PERF|` timings, `A11Y|` audit lines and `RELEASE|` checks.
- The accessibility audit test is a report, not a gate (96 items at the last run, mostly Dynamic Type and contrast notes on dimmed or system controls). Read the list after UI changes.
- A SwiftUI `body` with many modifiers can fail with "unable to type-check this expression in reasonable time". Split the view (see `cell` in `TimelineStrip.swift`).
- What is left needs the user: Apple Developer account, a Mac, tests on an iPhone, the store listing. See `docs/RELEASE_CHECKLIST.md`.
- The user has no Mac. From Windows, the only validation available is pushing and reading the CI result (`gh run list`, `gh run view <id> --log`). Private-repo macOS minutes are limited and runners can sit queued for a long time, so push in batches; docs-only pushes do not trigger a build.

## How the code is organised

- `Domain/` holds the model and every editing rule as pure functions on values (`TimelineEditor`), with no UI or AVFoundation. New features start here, with tests.
- `Rendering/CompositionBuilder.build` turns a project into an AVFoundation composition for both preview and export. `FrameCompositor` draws every frame with Core Image: background, overlays marked behind the video, the clip (green screen, look, placement or Pan & Zoom move), transitions, then overlays on top.
- Clips alternate between two video tracks and two audio tracks so neighbours can overlap in a transition.
- An overlay without keyframes is placed once; an animated one is rasterised at the largest size it reaches and transformed per frame.
- Pan & Zoom is plain arithmetic in `Domain/PanZoom.swift` (`MotionPath`, `PictureGeometry`, `PanZoomPreset`), in fractions of the canvas and of the clip's length; it has no UI or AVFoundation in it, so it can be carried to other platforms. A clip's `framing` is the Start position and `motion` holds the End, easing, timing window and extra positions. `FrameLayer.placement(at:)` blends the placements of two stops; that equals placing the blended position because zoom and shift enter a placement in a straight line. Preview and export both go through it.
- The Pan & Zoom panel (`Editor/PanZoomPanel.swift`) is a session on `EditorViewModel` (`beginPanZoom` to `applyPanZoom` or `cancelPanZoom`) with its own undo and redo stacks; any other edit applies it first.
- A photo on the main row is a short video written by `Media/StillMovieWriter` and used as a still-frame clip.
- `EditorViewModel` is the only thing the screens talk to. `apply` is one undo step; `beginInteractiveEdit` / `endInteractiveEdit` wrap a drag or an open sheet into one undo step.
- Project files are JSON with `formatVersion` (now 7). New fields decode with defaults via `decodeIfPresent`, so older files open.
- Editing is done from Windows with no Swift compiler, so desk-check carefully before pushing: each push costs a Mac build.

## First-build notes (kept for reference; the build now passes)

1. `xcodebuild -version`, then build the `NirvaishStudio` scheme for a simulator.
2. Fix compile errors. The riskiest spots, written from memory without a compiler:
   - `NirvaishStudio.xcodeproj/project.pbxproj` was hand-written (Xcode 16 format with synchronized folders). If Xcode refuses it, create a new iOS App project named NirvaishStudio with a unit-test target and point it at the existing `NirvaishStudio/` and `NirvaishStudioTests/` folders. Settings to carry over: iOS 18.0 target, Swift 5 language mode, bundle id `com.nirvaish.studio`, iPhone only, `NSPhotoLibraryAddUsageDescription`.
   - `Editor/TimelineStrip.swift`: iOS 18 scroll APIs (`ScrollPosition`, `onScrollGeometryChange`, `onScrollPhaseChange`).
   - `Export/ExportService.swift`: uses the older `export()` / `progress` API on purpose (deprecated in iOS 18 but known). Moving to `export(to:as:)` and `states(updateInterval:)` is a welcome cleanup once it compiles.
   - `Media/MediaImporter.swift`: `PickedMovie` Transferable.
3. Run the tests. `ExportIntegrationTests` exports real files and checks their size and length; that is the proof the engine works.
4. Launch in the simulator and walk the Phase 1 checklist in `docs/STATUS.md`.
5. Only then commit, and update `docs/STATUS.md` with real results.

## Decisions already made

- Deployment target iOS 18.0 (the brief suggested 18.6; nothing used needs more than 18.0).
- Swift 5 language mode for now. Swift 6 strict concurrency is a later step, once there is a compiler to check it.
- No third-party dependencies. The repositories listed in the brief have not been evaluated.
- Transitions overlap the two clips, so the project gets shorter by the transition's length.
- Captions use Apple's Speech framework with on-device recognition required; a language the phone cannot recognise without a server is not offered. No sound leaves the phone.
- Chroma key lives on clips and photo overlays; "behind the video" overlays supply the replacement background. There is no video overlay (picture-in-picture).
- Time is `MediaTime`: integer ticks at 60 000 per second, converted to `CMTime` at the AVFoundation boundary.
- Projects are JSON files plus a Media folder, not SwiftData. `formatVersion` and `ProjectMigrator` handle future changes.
- Preview and export both go through `CompositionBuilder.build`, so they cannot drift apart.
- Exports are rendered to SDR Rec. 709. HDR output is not offered.
- Every edit goes through `TimelineEditor`; views never mutate the timeline directly.

## Rules from the brief worth repeating

- Never show a control for a feature that does not work.
- Never report a test as passed unless it ran.
- Simulator results are not iPhone results; keep them separate in `docs/STATUS.md`.
