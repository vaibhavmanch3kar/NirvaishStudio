# Status

Last updated 21 December 2026.

## Validation so far

| Check | Result |
|---|---|
| Compiles in Xcode | **Not run** (written on Windows; no Mac or CI run yet) |
| Unit tests | **Not run** |
| Export tests (real files written and read back) | **Not run** |
| Simulator walkthrough | **Not run** |
| Physical iPhone | **Not run** |

Until the first row is green, everything below is "written", not "working".

## Phase 1 features

| Feature | Written | Automated test written | Verified |
|---|---|---|---|
| Create, rename, duplicate, delete projects | Yes | Yes | No |
| Search and sort projects | Yes | No | No |
| Autosave after every edit, atomic writes | Yes | Yes (save and reload) | No |
| Project format version check | Yes | Yes | No |
| Import video from Photos | Yes | No (needs UI) | No |
| Import video from Files | Yes | Yes (importer) | No |
| Reject files that are not video | Yes | Yes | No |
| Preview playback and scrubbing | Yes | No | No |
| Trim by dragging clip edges | Yes | Yes (rules) | No |
| Split at playhead | Yes | Yes (rules) | No |
| Duplicate, reorder, delete clips | Yes | Yes (rules) | No |
| Clip volume and mute | Yes | Partly (clamping) | No |
| Undo and redo | Yes | Yes | No |
| Timeline pinch zoom, thumbnails | Yes | No | No |
| Export 480p to 4K, 24 to 60 fps, H.264/HEVC, MP4/MOV | Yes | Yes (720p and 480p H.264) | No |
| Export progress and cancel | Yes | Progress only | No |
| Save to Photos, share | Yes | No | No |
| Portrait and landscape editor layout | Yes | No | No |
| Light and dark theme (home), dark editor | Yes | No | No |

## Simulator walkthrough to do after the first successful build

1. Create a 9:16 project. Add two videos from Photos.
2. Play, pause, scrub. The picture should follow the finger frame by frame.
3. Select a clip, drag each yellow edge, release. Undo, redo.
4. Split in the middle of a clip. Delete one half. Duplicate the other. Move it earlier.
5. Change a clip's volume, mute another.
6. Leave the editor, reopen the project: everything should be as it was left.
7. Export 1080p H.264 MP4. Check the size and length shown. Save to Photos and play it there.
8. Start a second export and cancel it.
9. Rotate to landscape and repeat steps 2 to 4.

## Known limitations of what is written

- One video track only. Photos, text, music and voice-over cannot be added yet.
- Clips sit back to back; there are no gaps and no transitions.
- A source that does not match the canvas shape is shown whole with black bars. There is no crop, zoom or blurred background yet.
- The preview is rebuilt after every edit, so the picture may flash briefly.
- Export uses Apple's highest-quality preset. Bitrate cannot be chosen and no file size is estimated beforehand.
- HDR footage is exported as SDR.
- iOS may pause an export if the app is sent to the background.
- 4K and HEVC depend on the device; the simulator says little about them.
- The interface is English only. Marathi and Hindi text arrive with titles in Phase 2.
- No app icon yet.

## Pending physical iPhone tests

Everything in section 21 of the brief: 4K and HEVC encoding, heat, battery, long exports, memory, storage pressure, Photos and Files on a real library.

## Open-source research

Not done. Phase 1 uses only Apple frameworks, so there is nothing to license. The repositories named in the brief should be evaluated before Phase 2 or 3 if a need appears; their licences as listed in the brief are unverified.
