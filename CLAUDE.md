# Nirvaish Studio: notes for the next session

Read `docs/STATUS.md` first. The full brief is `docs/MASTER_PROMPT.md`.

## Where things stand

- Phases 1 to 4 of the master prompt were written on Windows on 2026-12-21 and pushed to the private repo `vaibhavmanch3kar/NirvaishStudio`. The GitHub Actions macOS build (Xcode 16.4) is the only compiler this project has seen. Results per phase are in `docs/STATUS.md`: all four compiled at the first attempt and the latest run passed 124 of 124 tests.
- **The UI has never been launched or touched.** Everything on screen, the voice-over recorder and speech recognition are unverified. The next job is the simulator walkthrough in `docs/STATUS.md`, which needs a Mac.
- Phase 5 of the master prompt (regression, accessibility, performance, App Store preparation) has not been started. Most of it needs a Mac or an iPhone.
- The user has no Mac. From Windows, the only validation available is pushing and reading the CI result (`gh run list`, `gh run view <id> --log`). Private-repo macOS minutes are limited and runners can sit queued for a long time, so push in batches; docs-only pushes do not trigger a build.

## How the code is organised

- `Domain/` holds the model and every editing rule as pure functions on values (`TimelineEditor`), with no UI or AVFoundation. New features start here, with tests.
- `Rendering/CompositionBuilder.build` turns a project into an AVFoundation composition for both preview and export. `FrameCompositor` draws every frame with Core Image: background, overlays marked behind the video, the clip (green screen, look, placement or slow move), transitions, then overlays on top.
- Clips alternate between two video tracks and two audio tracks so neighbours can overlap in a transition.
- An overlay without keyframes is placed once; an animated one is rasterised at the largest size it reaches and transformed per frame.
- `EditorViewModel` is the only thing the screens talk to. `apply` is one undo step; `beginInteractiveEdit` / `endInteractiveEdit` wrap a drag or an open sheet into one undo step.
- Project files are JSON with `formatVersion` (now 4). New fields decode with defaults via `decodeIfPresent`, so older files open.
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
