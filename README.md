# Nirvaish Studio

A native iPhone video editor: offline, no account, no watermark. Written in Swift with SwiftUI and AVFoundation, with no third-party code.

**State on 22 December 2026: all five phases compile and every automated test passes on a GitHub-hosted Mac: 133 unit and export tests, and 14 UI tests that launch the app in iPhone simulators and use it.** No person has used the app and it has never run on a real iPhone. Publishing needs an Apple Developer account and a Mac. See [docs/STATUS.md](docs/STATUS.md) and [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md).

## What it contains

- **Projects:** create (16:9, 9:16, 1:1, 4:5) blank or from twelve creator presets, rename, duplicate, delete, search, sort. Saved automatically after every edit.
- **Import** videos and photos from Photos or Files, audio from Files. Originals are never changed; the app works on its own copy.
- **Main video track:** trim, split, duplicate, reorder, delete, volume and mute, speed from 0.25x to 4x, fit or fill framing with zoom, turn and mirror, Pan & Zoom with a Start and an End position (pinch and drag on the preview), photos as clips, colour filters and adjustments, green or blue screen, and six transitions between clips.
- **Titles and photos** on top of the video or behind it, in Marathi, Hindi or any other script the iPhone has a font for. Move, resize, rotate, fade, and animate with keyframes.
- **Sound:** added music with volume and fades, voice-over recording, music that lowers under voice, a clip's sound separated onto its own row, silences cut out, and captions made from speech on the phone itself.
- **Undo and redo** for every edit.
- **Export** to MP4 or MOV, H.264 or HEVC, 480p to 4K, 24 to 60 fps, with progress and cancel. Save to Photos or share.

Nothing is uploaded: there is no account, no tracking and no server.

Not there: picture-in-picture video, masks, blur effects, reverse, subtitle files, and most of the AI tools the brief lists. Nothing in the interface offers them.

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
