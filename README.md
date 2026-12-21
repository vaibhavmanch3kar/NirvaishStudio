# Nirvaish Studio

A native iPhone video editor: offline, no account, no watermark. Written in Swift with SwiftUI and AVFoundation, with no third-party code.

**State on 21 December 2026: Phase 1 compiles and all 36 automated tests pass on a GitHub-hosted Mac, including real exports.** Nobody has yet opened the app in a simulator or on an iPhone, so the screens themselves are untested. See [docs/STATUS.md](docs/STATUS.md).

## What Phase 1 contains

- Projects: create (16:9, 9:16, 1:1, 4:5), rename, duplicate, delete, search, sort. Saved automatically after every edit.
- Import videos from Photos or Files. Originals are never changed; the app works on its own copy.
- Live preview with play, pause and frame-accurate scrubbing.
- One video track: trim by dragging clip edges, split at the playhead, duplicate, reorder, delete, per-clip volume and mute, undo and redo.
- Export to MP4 or MOV, H.264 or HEVC, 480p to 4K, 24 to 60 fps, with progress and cancel. Save to Photos or share.

Not in Phase 1: extra tracks, text, music, transitions, filters, speed, keyframes, AI tools. Nothing in the app's interface offers them.

## Building it

A Mac with Xcode 16 or later is required, or a macOS build service.

**On a Mac:** open `NirvaishStudio.xcodeproj`, pick an iPhone simulator, press Run. Tests: Product > Test, or

```
xcodebuild test -project NirvaishStudio.xcodeproj -scheme NirvaishStudio -destination 'platform=iOS Simulator,name=iPhone 16'
```

**Without a Mac:** push this folder to a GitHub repository. `.github/workflows/ci.yml` builds the app and runs every test on a GitHub-hosted Mac, and keeps the logs. That proves the code compiles and the export engine works, but it cannot put the app on a phone.

**On a real iPhone:** needs a Mac (or cloud Mac) with Xcode and an Apple ID to sign the build.

## Layout

```
NirvaishStudio/            app source
  Domain/                  editing model and rules (no UI, no AVFoundation)
  Persistence/             project files on disk
  Media/                   import and thumbnails
  Rendering/               timeline -> AVFoundation composition
  Export/                  export engine and screen
  Editor/                  editor screen, timeline, player
  Home/                    project list, new project
  App/                     entry point, settings
  DesignSystem/            colours, haptics
NirvaishStudioTests/       unit tests and export tests
docs/                      original brief, prompts, status
```
