# Nirvaish Studio: notes for the next session

Read `docs/STATUS.md` first. The full brief is `docs/MASTER_PROMPT.md`.

## Where things stand

- Phase 1 source, tests, Xcode project and CI workflow were written on Windows on 2026-12-21. **Nothing has been compiled, run or tested.** Do not describe any feature as working until a build and the tests have actually passed.
- No commit has been made yet. The brief asks for a git checkpoint only after validation.

## First job on a Mac (or in CI)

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
- No third-party dependencies in Phase 1. The repositories listed in the brief have not been evaluated.
- Time is `MediaTime`: integer ticks at 60 000 per second, converted to `CMTime` at the AVFoundation boundary.
- Projects are JSON files plus a Media folder, not SwiftData. `formatVersion` and `ProjectMigrator` handle future changes.
- Preview and export both go through `CompositionBuilder.build`, so they cannot drift apart.
- Exports are rendered to SDR Rec. 709. HDR output is not offered.
- Every edit goes through `TimelineEditor`; views never mutate the timeline directly.

## Rules from the brief worth repeating

- Never show a control for a feature that does not work.
- Never report a test as passed unless it ran.
- Simulator results are not iPhone results; keep them separate in `docs/STATUS.md`.
