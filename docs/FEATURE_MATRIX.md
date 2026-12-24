# Feature matrix

Last updated 24 December 2026. The scope is `docs/PRODUCT_VISION.md`. This table covers the iPhone app only; no other platform exists.

## What the statuses mean

| Status | Meaning |
|---|---|
| Planned | Asked for. No code. |
| In Development | Part of it works; the rest is missing. The last column says which part. |
| Implemented | Code exists and compiles, but no automated test has exercised the feature itself. |
| Tested | Automated tests pass in an iPhone simulator on GitHub's Mac. |
| Verified | A person has confirmed it on a real iPhone. |
| Not Supported | Decided against, or not possible. |

**Nothing is Verified.** The app has never run on a real iPhone and no person has used it. "Tested" means a simulator test passed, nothing more.

Count of the 115 features below (the three platform rows aside): 45 Tested, 8 Implemented, 9 In Development, 53 Planned, 0 Verified, 0 Not Supported.

## Platforms

| Feature | Status | What exists today |
|---|---|---|
| iPhone app | In Development | All five phases of the original brief pass automated tests in simulators. Never run on a real iPhone. |
| Android app | Planned | Not to be started until the iPhone app is stable. |
| Windows and macOS apps | Planned | To be explored after Android. |

## Core video editing

| Feature | Status | What exists today |
|---|---|---|
| Multi-layer video editing | Tested | A main video track with videos, photos, titles and sound layered above it. Placement checked in an exported file. |
| Video layers, more than one | Tested | Any number of videos on top, each with its own place, size, angle, opacity, green screen, keyframes, volume and mute. Tested with flat-colour clips; the Photos and Files pickers that add one were never operated. |
| Image layers | Tested | Photos above or behind the video; placement checked in exported files. |
| Audio layers | Tested | Added sound on its own rows; heard in exported files. |
| Text layers | Tested | Titles, including Marathi and Hindi text. Four system typefaces, slanted, alignment, outline, letter and line spacing. No font library. |
| Handwriting layers | Planned | Drawing with a finger or Apple's PencilKit; free to build. |
| Trim, split (slice), duplicate, delete, reorder clips | Tested | Rules by unit test; split, trim, delete and duplicate by UI test. Reordering has not been operated. |
| Frame-by-frame trimming | In Development | Trim is by dragging a clip's edge. There is no step-one-frame control. |
| Merge clips into one | Planned | Clips already play back joined; there is no command that makes two clips one. |
| Crop, resize, mirror, quarter-turn rotate | Tested | Fit or fill, zoom, offset, mirror and 90-degree turns, checked in exports. Rotation by any angle is not built for clips. |
| Reverse video | Tested | A backwards copy of the clip's part of the video is written (up to ten minutes), sound reversed too; can be turned forwards again. Exported file checked. Never tried on real phone footage or HDR video. |
| Speed control, slow and fast motion | Tested | 0.25x to 4x, constant across the clip. Slow motion repeats frames; it does not create in-between frames. |
| Speed ramping | Tested | Four shapes or five points you set, 0.25x to 4x; the change is made of 40 short steps, not a perfectly smooth curve. Exported file checked. Clips with sound keep their pitch. |
| Freeze frame | Tested | Holds the frame at the playhead for 2 s (1 to 30 s adjustable). Exported file checked. |
| Picture-in-picture | Tested | Photos and videos on top of the main video, with keyframes. |
| Real-time preview | Implemented | Plays in the simulator tests. Smoothness on a phone has never been measured. |
| Video capture and recording (camera) | Planned | Only voice recording exists. |
| Export in HD and Full HD | Tested | 480p, 720p and 1080p files written and read back in tests. |
| Export in 4K | Implemented | The option exists; no 4K export has ever been run. |
| Aspect ratios, frame rates, export formats | In Development | 16:9, 9:16, 1:1, 4:5, 3:4, 4:3, 21:9; 24, 25, 30, 60 fps; H.264 and HEVC; MP4 and MOV. Tests cover H.264 MP4 only. No custom shape. |
| Undo and redo | Tested | 100 steps. |

## Advanced visual editing

| Feature | Status | What exists today |
|---|---|---|
| Chroma key (green screen) | Tested | Hue and strength only; no spill or edge controls. Tested on flat green, never on real footage. |
| Blending modes | Planned | Core Image has them; free to build. |
| Pan & Zoom (Ken Burns) | Tested | Start and End positions, pinch and drag on the preview, link, four paces, a section of the clip, extra positions, nine ready-made moves, copy and paste, split keeps the picture in place. Measured in exported files and operated on screen in the simulator. Not on a real iPhone; 4K not encoded. |
| Photo as a clip | Tested | A photo on the main video row, 4 seconds by default. The picker itself was never operated. |
| Keyframe animation | In Development | Titles and photos: place, size, angle, opacity (tested). Clips: framing only, through Pan & Zoom. Colour and volume have no keyframes. |
| Motion tracking | Planned | Apple's Vision framework can track an object on the phone; free, substantial work. |
| Colour correction and adjustment | Tested | Seven adjustments, drawn and exported in tests. |
| Colour grading | In Development | The seven adjustments only. No wheels, curves or scopes. |
| Video filters | Tested | Nine filters. |
| Video effects (blur, glitch and the like) | Planned |  |
| Animated transitions | Tested | Six: crossfade, through black, through white, slide, wipe, zoom. Set from a button on the join between two clips; "Use on every join" is tested in the editing code but its button has not been pressed in a UI test. |
| 3D transitions | Planned |  |
| Clip graphics | Planned |  |
| Animated PNG support | Planned |  |
| Static stickers | In Development | Any photo or transparent PNG can be placed as a layer. There is no sticker library. |
| Animated stickers | Planned |  |
| Text overlays | Tested |  |
| Animated titles | In Development | Titles can be animated with keyframes. There are no ready-made title animations. |
| Background removal without a green screen | Planned | Apple's Vision framework separates people from the background on the phone; free. |
| Masking | Planned |  |
| Opacity control | In Development | Titles and photos (tested). Not for video clips. |
| Video stabilisation | Planned | Apple offers no ready-made stabiliser for footage already shot; it has to be built on Vision's frame alignment. Large piece of work. |
| Custom LUT files | Planned | Reading .cube files into Core Image is feasible and free. |

## Audio

| Feature | Status | What exists today |
|---|---|---|
| Multiple audio tracks | Tested |  |
| Voice recording and voice-over | Tested | Recorded in the simulator by UI test. Never with a real microphone and voice. |
| Background music | Tested | From the user's own files. The app ships no music. |
| Sound effects | Planned | Needs a licensed library: see the dependency list. |
| Audio fade-in and fade-out | Tested |  |
| Audio ducking | Tested | Music drops under voice clips; not under speech in the main video. |
| Audio extraction | In Development | A clip's sound can be separated onto its own row (tested). Saving sound alone as a file is not built. |
| Volume envelopes | Planned | Only one volume per clip plus fades. |
| Audio filters | Planned |  |
| EQ presets | Planned |  |
| Noise reduction | Planned |  |
| Voice enhancement | Planned |  |
| Beat synchronisation | Planned |  |
| Waveform display | Tested | Loudness bars on sound clips and along the bottom of video clips that have sound. The numbers are unit-tested; the drawing is seen in a simulator screenshot. A clip playing backwards shows its bars forwards. |
| Row lock, mute and hide | Tested | A button at the left end of each row. Hidden and muted rows are left out of preview and export; the export sheet says so. Limits: undo can reverse edits made before a lock; a row with nothing switched on still lets items drop to the lowest free row; an emptied row forgets its switches; only layer rows can be hidden. |
| Glass look | Implemented | Backdrop, translucent panels, cards, gradient buttons, press and panel motion. Screens checked by screenshot in a simulator; contrast audit went from 95 remarks to 120, then 110 after sheets were made solid, so some small grey text on glass still fails; never seen on a real iPhone. |
| Time ruler | Tested | Marks and labels that adapt to the zoom. |
| Snapping while dragging | Implemented | Ends catch on the playhead, joins and other items, with a guide line and a tap. The rule is unit-tested; no test drags an item onto an edge. Scrubbing does not snap; the start of a main clip snaps only to the playhead. |
| Syncing separately recorded sound to video | Planned |  |

## AI-assisted features

Everything built so far runs on the phone. No outside AI service is used.

| Feature | Status | What exists today |
|---|---|---|
| Automatic captions and subtitles | Implemented | Built on Apple's on-device recogniser. Recognition has never been run: it needs a real phone and voice. |
| Speech-to-text transcription | Implemented | Same engine as captions. No transcript export. |
| Multilingual captions | Implemented | Offers whichever languages the iPhone can recognise without a server. Whether Marathi and Hindi are among them is unchecked. Translation is not built. |
| Automatic silence removal | Tested | Loudness measurement, on the phone. |
| AI background removal | Planned | On-device, free (Vision). |
| AI-assisted colour correction | Planned | Core Image's automatic adjustment; on-device, free. |
| Automatic scene detection | Planned | Can be done on-device by comparing frames. |
| Smart reframing | Planned | On-device with Vision's face and subject detection. |
| Blur detection | Planned | On-device. |
| Text-to-speech | Planned | Apple's built-in voices are free and on-device; which Indian-language voices a phone has is unchecked. Studio-quality voices need a paid service. |
| AI object removal (Magic Remover) | Planned | No Apple framework does this for video. Needs our own model or a paid cloud service: see the dependency list. |
| AI style effects | Planned | Needs a model: see the dependency list. |
| AI video enhancement | Planned | Needs a model: see the dependency list. |
| Automatic highlights | Planned |  |
| Editing recommendations | Planned |  |

## Templates and assets

| Feature | Status | What exists today |
|---|---|---|
| Creator presets | Tested | Twelve presets that set shape, frame rate, guide lines, title style and export size. They are starting settings, not templates with media and animation. |
| Editable templates with replaceable media, text, transitions, animation and audio | Planned | Needs a template format first. |
| Template browsing, categories, search, favourites, recently used, trending | Planned | A built-in set can ship inside the app. A catalogue of thousands, and anything 'trending', needs a server. |
| Asset library: music, sound effects, stock images and video, stickers, fonts, overlays, backgrounds, LUTs, title animations | Planned | Nothing ships today. Every item needs a licence that allows redistribution inside an app. |
| Asset search, preview, download, offline cache, favourites | Planned | Needs hosting. |

## Projects and media

| Feature | Status | What exists today |
|---|---|---|
| Video, photo and audio support | Tested |  |
| Automatic project saving | Tested | After every edit, written atomically. |
| Surviving a crash or the app being closed | Tested | Edits are on disk after each change; a UI test closes and reopens the app. There is no recovery screen. |
| Project duplication | Tested |  |
| Non-destructive editing | Tested | Source files are never changed; a project is a list of edits. |
| Watermark-free export | Tested | The app adds no watermark. |
| Privacy-first offline editing | Tested | The app contains no networking code; every build on GitHub fails if any appears. A privacy manifest is included. Not checked by watching network traffic on a phone. |
| Sharing to other apps | Implemented | The system share sheet after export; never operated. Direct posting to a social network is not built. |
| Central media library | Planned |  |
| Project backup and restore | Planned |  |
| Import and export of projects | Planned |  |
| Cross-platform project compatibility | In Development | The format is plain JSON with a version number. No other platform exists to read it. |

## Release-readiness features (24 December 2026)

The last column also gives the classification the release audit asked for.

| Feature | Status | What exists today |
|---|---|---|
| Edit Doctor: check a project before export | Tested | Working with limitations. Rules, fixes and the screen pass tests in the simulator. Limits set by arithmetic; the focus limit alone was tried on real video on a PC (98 stretches, no false alarm, heavy blur caught, mild blur missed); three frames and two minutes of sound per clip; first 24 clips. |
| Edit Doctor: one-tap fixes with Undo | Tested | Verified and working in the simulator: move a title inside, fill the frame, brighten. |
| Export check: finished file compared with the settings | Tested | Working with limitations: size, length, frame rate and presence of sound only. |
| MultiPublish: versions for other platforms | Tested | Working with limitations: a centred crop, not subject tracking; each version copies the media. |
| Private Studio page | Tested | Verified and working in the simulator. Shows iOS's own permission answers. |
| Privacy policy readable in the app | Tested | Text is a draft a lawyer has not checked. |
| Removing projects that cannot be read | Tested | Unit test only; the Settings button has not been pressed by a test. |
| Edit Doctor: music against speech, colour, composition, spelling | Planned | Not built. |
| MultiPublish: follow the subject; export all versions in one step | Planned | Not built. |
| Project Time Machine (named restore points) | Planned | Not built. |
| Brand Memory (saved logo, colours, title style) | Planned | Not built. |
| Smart Project Rescue: relink a missing file | Planned | Missing files are reported by Edit Doctor; they cannot be relinked. |
| Small Business Reel Express | Planned | Needs original templates and licensed music. |
| Beginner Assist | Planned | Not built. |
| Regional Creator Studio: Marathi and Hindi interface | Planned | Titles in Devanagari work; the interface is English only. |

## Support and learning

| Feature | Status | What exists today |
|---|---|---|
| Interactive onboarding and in-app tutorials | Planned |  |
| Frequently asked questions and searchable help | Planned | Can ship inside the app, offline. |
| Email support, feedback and bug reports | Planned | Needs a support address from the owner. |
| Diagnostic log sharing with consent | Planned |  |
| Help desk, community forum, feature requests | Planned | Need a hosted service: see the dependency list. |

## How each tested feature was checked

The tests behind each "Tested" entry, and the list of things no test has reached, are in `docs/STATUS.md` and `docs/TEST_RESULTS.md`.
