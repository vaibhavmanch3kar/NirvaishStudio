# Status

Last updated 22 December 2026.

## Validation so far

Every build and test below ran on a GitHub-hosted Mac (Xcode 16.4) in iPhone simulators. **Nothing has run on a physical iPhone, and no person has used the app.** Since Phase 5 the app is launched and driven by automated UI tests, and I have looked at the screenshots they take.

| Phase | Commit | Run | Result |
|---|---|---|---|
| 1 | dc09bab | 50848078095 | Compiled; 36 of 36 tests passed |
| 2 | e4e527f | 50853059012 | Compiled; 62 of 62 tests passed |
| 3 | 72adf7c | 50855824224 | Compiled; 92 of 92 tests passed |
| 4 | 3a57e89 | 50859270882 | Compiled; 124 of 124 tests passed |
| 5 | bc5f3d5 | 50882362261 | Compiled; 133 of 133 unit tests and 14 of 14 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release build for a real iPhone compiled |
| Layers and timing | 9c1e43b | 50962980555 | Compiled; 166 of 166 unit tests and 18 of 18 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release archive made |
| Workspace and cuts | 7f56086 | 50972904046 | Compiled; 170 of 170 unit tests and 20 of 20 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release archive made |
| Title lettering, backwards-copy fix | 31c76f3 | 50983402359 | Compiled; 174 of 174 unit tests and 20 of 20 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release archive made |
| Row lock, mute and hide; glass look | (main, 23 December) | 51148078100 | Compiled; 218 of 218 unit tests and 22 of 22 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release archive made. The accessibility audit rose from 95 to 120 remarks; see `docs/TEST_RESULTS.md` |
| Pan & Zoom, photo as a clip | 428c692, then the landscape fix | 51247736384, 51257331903 | First run: compiled, 276 of 276 unit tests, Pan & Zoom UI tests 3 of 3, one layout test failed on all three sizes (More did not open in the landscape panel). After the fix: 276 unit, 23 UI plus 3 Pan & Zoom UI on iPhone Air, layout 3 of 3 on the small and the large iPhone, archive made. Audit 104 remarks |
| Contrast change after the audit | 1c2289b | 51160263205 | All tests passed again (218 unit, 22 UI, layout on small and large); audit 110 remarks, still above the 95 before the glass look |
| Signed build with row controls and glass look | 1c2289b | 51178042201 | Signed and uploaded as build 1.0.0 (4). Not yet installed on an iPhone |
| Signed build | testflight branch | 51145765448 | Signed for the App Store and uploaded; build 1.0.0 (3) is in TestFlight. Not yet installed on an iPhone |
| Timeline ruler, snapping, waveforms, join button | 5110e64 | 51014695801 | Compiled; 197 of 197 unit tests and 21 of 21 UI tests passed; layout tests passed on a small and a large iPhone; unsigned Release archive made. GitHub had no free Mac for the first two attempts; the third ran. |

Phase 5 took five pushes: one compile error, one run GitHub never gave a Mac to, then two rounds of fixes to faults the first screenshots and the accessibility audit showed. Details are in `docs/TEST_RESULTS.md`.

| Check | Result |
|---|---|
| Compiles in Xcode, Debug and Release | Yes |
| Unit tests of the editing rules | Passed |
| Export tests (real files written, pixels and sound read back) | Passed |
| UI tests driving the app in a simulator | Passed, on iPhone Air; layout on iPhone SE (3rd generation) and iPhone 17 Pro Max |
| A person tapping through the app | **Not done** |
| Physical iPhone | **Not done** |

What the tests prove: the editing rules, project storage and format upgrades, import, and the renderer. Export tests write real video files and read pixels and sound back, so placement, colour, transitions, speed, overlays, green screen, animation and the audio mix are checked on the finished file.

What the UI tests add: the app launches; projects can be created, renamed, duplicated and deleted; scrubbing, split, trim by dragging, undo, redo, delete, duplicate, playback, adding and animating a title, clip speed, audio controls, voice-over recording, the microphone-refused message, export, cancelling an export, and edits surviving the app being closed all work in a simulator.

What nothing proves yet: the Photos and Files pickers (the tests use a generated demo project instead), pinch and two-finger gestures, dragging a title on the preview, the green-screen, slow-move, transition and filter controls, the Sound menu (separate sound, cut silences, captions), reordering clips, and anything about how it feels to a person. "By test" below means an automated test passed.

## Features

### Phase 1: projects, one video track, export

| Feature | Verified |
|---|---|
| Create, rename, duplicate, delete projects | By test |
| Search and sort projects | No |
| Autosave after every edit, atomic writes | By test |
| Project format version check and upgrade | By test |
| Import video from Files; reject files that are not video | By test |
| Import video from Photos | No (needs the screen) |
| Preview playback and scrubbing | No |
| Trim, split, duplicate, reorder, delete clips | By test (rules) |
| Clip volume and mute | By test (rules) |
| Undo and redo | By test |
| Timeline pinch zoom, thumbnails | No |
| Export 480p to 4K, 24 to 60 fps, H.264/HEVC, MP4/MOV | By test for 720p and 480p H.264 MP4 only |
| Export progress and cancel | Progress by test; cancel no |
| Save to Photos, share | No |
| Portrait and landscape editor layout | No |

### Phase 2: titles, photos, extra sound

| Feature | Verified |
|---|---|
| Titles with colour, bold, box, shadow; Marathi and Hindi text | By test (rendered and exported) |
| Photos on top of the video | By test (exported where and when placed) |
| Move, trim, duplicate, delete titles, photos and audio; rows | By test (rules) |
| Added audio with volume, mute, fades | By test (heard in the export) |
| Dragging and pinching overlays on the preview | No |
| Text and photo editor sheet | No |

### Phase 3: speed, framing, colour, transitions, voice-over, presets

| Feature | Verified |
|---|---|
| Clip speed 0.25x to 4x | By test (rules and export length) |
| Fit and fill framing, zoom, offset, quarter turns, mirror | By test (maths and export) |
| Nine colour filters and seven adjustments | By test (drawn); saturation in an export |
| Six transitions (crossfade, through black, through white, slide, wipe, zoom) | By test (drawn); crossfade and wipe in exports |
| Twelve creator presets that make ordinary editable projects | By test |
| Safe-area guide lines on the preview | No |
| Voice-over recording | **No. Cannot be tested without a microphone and a person** |
| Clip adjustment sheet | No |

### Phase 4: animation, green screen, smarter sound, captions

| Feature | Verified |
|---|---|
| Keyframes on titles and photos (place, size, angle, opacity) | By test (rules, drawn, export) |
| Titles and photos behind the video | By test (export) |
| Green or blue screen on clips and photos | By test (drawn and export) |
| Pan & Zoom on a clip: Start and End positions, link, pace, section of the clip, extra positions, ready-made moves, split and trim | By test (maths, the editing session, measured in exported files, and operated on screen with pinch and drag in the simulator) |
| A photo as a clip on the main video row | By test (rules and export); the Photos picker itself no |
| Music lowers under voice clips | By test (rules and heard in the export) |
| Separate a clip's sound onto its own row | By test (rules) |
| Cut out silences | By test (rules and on a real sound file); the button flow no |
| Captions from speech, on-device only | **No.** Grouping words into captions and copying the sound out are tested. Recognition itself is not: it needs a real voice and the phone's own speech models |
| Keyframe, green screen, sound and caption controls | No |

## Things only a person or a phone can check

1. The whole interface: see the walkthrough below.
2. Voice-over: permission prompt, recording while the video plays silently, a phone call or Bluetooth headset arriving mid-recording.
3. Captions: which languages the iPhone lists (Marathi and Hindi are offered only if that iPhone reports it can recognise them without a server, which I have not been able to check), and how accurate the result is.
4. Green screen on real footage. The tests use a flat pure green; real backdrops have shadows and spill, and the single Strength slider may not be enough.
5. Playback smoothness with looks, transitions, animation and green screen switched on. Only simulator timings exist (`docs/TEST_RESULTS.md`); they say little about a phone.
6. Everything in section 21 of the brief: 4K and HEVC, heat, battery, long exports, memory, storage pressure, real Photos and Files libraries.

## Walkthrough still to do by hand

The UI tests cover part of this in a simulator. It still needs a person, ideally on a real iPhone: use `docs/IPHONE_TEST_CHECKLIST.md`.

1. Create a 9:16 project from the Reels preset. Add two videos from Photos.
2. Play, pause, scrub. The picture should follow the finger.
3. Select a clip, drag each edge, release. Undo, redo. Split, delete, duplicate, move earlier.
4. Adjust: change speed, switch to Fill, add a filter, add a transition to the second clip, then Pan/Zoom: pinch the picture, unlink, set a different End.
5. Add a title, type Marathi text, drag and pinch it on the preview. Tap Animate, add a keyframe, move the playhead, drag the title: it should glide between the two places.
6. Add a photo, switch on Behind the video. Remove green from a green-screen clip and check the photo shows through.
7. Add music from Files. Record a voice-over. Switch on Lower under voice for the music and listen.
8. Sound menu: separate a clip's sound, cut out silences, make captions.
9. Leave the editor and reopen the project: everything should be as it was left.
10. Export 1080p. Check the file plays in Photos and matches the preview.
11. Rotate to landscape and repeat steps 2 to 5.

## Known limitations

- One main video track. There is no picture-in-picture video; only photos and titles sit above or behind it.
- Keyframes exist for titles and photos only. Clips have Pan & Zoom (Start, End and up to 24 positions between) for framing only; there are no keyframes for colour or volume. Pan & Zoom is for the main video row, not for videos placed on top.
- Green screen is a hue-and-strength key with no spill suppression or edge softening control.
- No masks, blur effects, reverse, freeze frame or blurred background.
- Separating sound works only on clips at normal speed.
- Cutting silences uses fixed settings (quieter than about -34 dB for 0.6 s or longer) and does not move titles or added sound along with the cut.
- Captions are ordinary titles. There is no subtitle file import or export, and no caption-wide styling after they are made.
- Ducking lowers music to a quarter under voice clips only, not under the speech in the main video.
- The preview is rebuilt after edits that change the clip structure, so the picture may flash briefly.
- Export uses Apple's highest-quality preset. Bitrate cannot be chosen and no file size is estimated beforehand.
- HDR footage is exported as SDR.
- iOS may pause an export if the app is sent to the background.
- The interface is English only. Marathi and Hindi are supported in titles, not in the app's own labels.
- The app icon is a simple one I drew; it is a starting point, not a designed icon.
- At the largest text size some labels are cut short (for example "Blank project" on the New project screen) and the tool labels crowd each other.
- Playing backwards makes an 8-bit copy (HDR is lost in that clip), up to ten minutes at a time.
- A change of speed is 40 short steps, not a smooth curve.
- The safe-area guide margins are my own cautious figures, not figures published by Instagram, YouTube or WhatsApp.

## GPU work: what was and was not done

Every frame is drawn by Core Image on a Metal-backed context. Titles and photos are rasterised once and only transformed per frame, animated ones included; the green-screen decision is a lookup cube built once per setting. That is design, not measurement: no frame rate, export time or memory figure has been taken, on a simulator or a phone.

## AI features: what was and was not done

The brief lists ten possible AI-assisted tools. Two were built, both running only on the phone: captions from speech (Apple's on-device recogniser; a language is offered only if the phone reports it needs no server) and silence removal (plain loudness measurement). Not built: scene detection, face-aware reframing, smart vertical cropping, background removal without a green screen, quality suggestions, highlight suggestions, duplicate detection, blur detection. No external AI service is used anywhere.

## Open-source research

Not done. Only Apple frameworks are used, so there is nothing to license. The repositories named in the brief have not been evaluated and their licences as listed there are unverified.
