# Architecture

Folder-by-folder notes are in `CLAUDE.md` ("How the code is organised"). In short:

- **Models**: plain value types for the project, timeline, clips, overlays and audio, saved as JSON with a format version and upgraded on load.
- **Timeline**: `TimelineEditor`, pure functions that take a timeline and return a new one or throw. Undo keeps snapshots (`EditHistory`, 100 steps).
- **Rendering**: `CompositionBuilder` turns a timeline into an AVFoundation composition on two alternating video tracks; `FrameCompositor` draws every frame with Core Image on Metal. Preview and export use the same path, so what is tested on the exported file is what the preview shows.
- **Storage**: `ProjectStore` keeps one folder per project with its media copied in; originals are never touched.
- **Screens**: SwiftUI views with one `@Observable` view model per screen.
- **Tests**: see `docs/TEST_PLAN.md`. `App/UITestSupport.swift` (DEBUG only) builds the demo project the UI tests use.

No third-party code. No network use.
