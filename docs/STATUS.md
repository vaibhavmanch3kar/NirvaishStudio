# Status

Last updated 21 December 2026.

## Validation so far

Every build and test below ran on a GitHub-hosted Mac (Xcode 16.4) in an iPhone simulator. Nothing has run on a physical iPhone, and nobody has opened the app and used it.

| Phase | Commit | Run | Result |
|---|---|---|---|
| 1 | dc09bab | 50848078095 | Compiled; 36 of 36 tests passed |
| 2 | e4e527f | 50853059012 | Compiled; 62 of 62 tests passed |
| 3 | 72adf7c | 50855824224 | Compiled; 92 of 92 tests passed |
| 4 | 3a57e89 | 50859270882 | Compiled; 124 of 124 tests passed |

| Check | Result |
|---|---|
| Compiles in Xcode | See the table above |
| Unit tests of the editing rules | See the table above |
| Export tests (real files written, pixels and sound read back) | See the table above |
| Simulator walkthrough (someone tapping through the app) | **Not run** |
| Physical iPhone | **Not run** |

What the tests prove: the editing rules, project storage and format upgrades, import, and the renderer. Export tests write real video files and read pixels and sound back, so placement, colour, transitions, speed, overlays, green screen, animation and the audio mix are checked on the finished file.

What they do not prove: anything about the screens. They compile, but layout, gestures, pickers, sheets, scrubbing and the recording flow have never been seen or touched. "By test" below means an automated test passed; every other row is unproven.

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
| Slow move across a clip | By test (maths and export) |
| Music lowers under voice clips | By test (rules and heard in the export) |
| Separate a clip's sound onto its own row | By test (rules) |
| Cut out silences | By test (rules and on a real sound file); the button flow no |
| Captions from speech, on-device only | **No.** Grouping words into captions and copying the sound out are tested. Recognition itself is not: it needs a real voice and the phone's own speech models |
| Keyframe, green screen, slow move, sound and caption controls | No |

## Things only a person or a phone can check

1. The whole interface: see the walkthrough below.
2. Voice-over: permission prompt, recording while the video plays silently, a phone call or Bluetooth headset arriving mid-recording.
3. Captions: which languages the iPhone lists (Marathi and Hindi are offered only if that iPhone reports it can recognise them without a server, which I have not been able to check), and how accurate the result is.
4. Green screen on real footage. The tests use a flat pure green; real backdrops have shadows and spill, and the single Strength slider may not be enough.
5. Playback smoothness with looks, transitions, animation and green screen switched on. No performance has been measured anywhere.
6. Everything in section 21 of the brief: 4K and HEVC, heat, battery, long exports, memory, storage pressure, real Photos and Files libraries.

## Simulator walkthrough to do

1. Create a 9:16 project from the Reels preset. Add two videos from Photos.
2. Play, pause, scrub. The picture should follow the finger.
3. Select a clip, drag each edge, release. Undo, redo. Split, delete, duplicate, move earlier.
4. Adjust: change speed, switch to Fill, add a filter, add a transition to the second clip, switch on the slow move.
5. Add a title, type Marathi text, drag and pinch it on the preview. Tap Animate, add a keyframe, move the playhead, drag the title: it should glide between the two places.
6. Add a photo, switch on Behind the video. Remove green from a green-screen clip and check the photo shows through.
7. Add music from Files. Record a voice-over. Switch on Lower under voice for the music and listen.
8. Sound menu: separate a clip's sound, cut out silences, make captions.
9. Leave the editor and reopen the project: everything should be as it was left.
10. Export 1080p. Check the file plays in Photos and matches the preview.
11. Rotate to landscape and repeat steps 2 to 5.

## Known limitations

- One main video track. There is no picture-in-picture video; only photos and titles sit above or behind it.
- Keyframes exist for titles and photos only. Clips have the slow move (start framing to end framing) but no free keyframes, and there are no keyframes for colour or volume.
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
- No app icon yet.
- The safe-area guide margins are my own cautious figures, not figures published by Instagram, YouTube or WhatsApp.

## GPU work: what was and was not done

Every frame is drawn by Core Image on a Metal-backed context. Titles and photos are rasterised once and only transformed per frame, animated ones included; the green-screen decision is a lookup cube built once per setting. That is design, not measurement: no frame rate, export time or memory figure has been taken, on a simulator or a phone.

## AI features: what was and was not done

The brief lists ten possible AI-assisted tools. Two were built, both running only on the phone: captions from speech (Apple's on-device recogniser; a language is offered only if the phone reports it needs no server) and silence removal (plain loudness measurement). Not built: scene detection, face-aware reframing, smart vertical cropping, background removal without a green screen, quality suggestions, highlight suggestions, duplicate detection, blur detection. No external AI service is used anywhere.

## Open-source research

Not done. Only Apple frameworks are used, so there is nothing to license. The repositories named in the brief have not been evaluated and their licences as listed there are unverified.
