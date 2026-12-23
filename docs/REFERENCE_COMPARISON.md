# Nirvaish Studio against the reference editor

Last updated 22 December 2026.

## What the reference is, and what it is not

The reference is a third-party tutorial (dated 2021) about another company's mobile editor. I read all of it. It describes six workflows: start a project and pick a shape, import media, trim and split, add a transition, add text, add music, and export. It does **not** describe reverse, speed, green screen, blending, keyframes, an asset store, or any numbers for export settings, and its screenshots carry no descriptions I could read. Where a row below says "not in the tutorial", the requirement comes from your brief, not from the reference.

Nothing was copied from the reference: no icons, artwork, names, layouts or assets. The icons in Nirvaish Studio are Apple's system symbols; the layout and colours are our own.

"Tested" below means automated tests passed in iPhone simulators on a rented Mac. **Nothing has been tried on a real iPhone, and no person has used the app.**

Status words: **Tested** (automated tests pass), **Built, untested by hand** (compiled and partly covered, but the control was never operated), **Part built**, **Not built**.

## 1. Workflows the tutorial describes

| Feature | Reference capability | Current implementation | Gap | Required improvement | Test status |
|---|---|---|---|---|---|
| New project | One button, then choose a shape | "New project" sheet: name, preset, shape, frame rate | None | None | Tested |
| Shapes | 16:9, 9:16, 1:1 recommended; 4:5 and 3:4 offered with a warning that some effects drop out | 16:9, 9:16, 1:1, 4:5, 3:4, 4:3, 21:9; every effect works in every shape | No custom shape | Custom width and height | Tested (render sizes and a 21:9 export) |
| Import | Device storage and linked cloud storage | Photos picker and Files picker, up to 10 at a time; files are copied into the project | No reorder-before-entering step; pickers never operated by a test | A media tray to order clips before the editor | Built, untested by hand (import code is tested; the pickers are not) |
| Select a clip | Tap; yellow border | Tap; teal border, trim handles, its controls appear at once | None | None | Tested |
| Trim to the left or right of the playhead | Two buttons | Menu on the selected clip: remove what comes before, or after, the playhead | None | None | Tested |
| Split at the playhead | One button | Split tool, always visible | None | None | Tested |
| Split and insert a freeze frame | One button | Same menu, and in Adjust: holds the frame for 2 s (1 to 30 s adjustable) | None | None | Tested, including the exported file |
| Undo | Button in a side strip | Undo and redo, always visible; in landscape they sit in the side strip | None | None | Tested |
| Transitions | Tap the join, pick one, adjust in a second panel, per join | A button on every join opens the transition sheet: six kinds (cross-fade, through black, through white, slide, wipe, zoom), length, and "Use on every join" | No spin, blur or 3D; no direction choice | More kinds; a direction choice | Tested for the six kinds, in the exported file |
| Text | Layer, Text, type, drag, corner handles, fonts, animations | Text tool; type; drag and pinch on the preview; four typefaces, bold, slanted, left/centre/right, outline, letter and line spacing, colour from a palette, dark box behind, shadow, size, angle, opacity; keyframe animation; any number of titles | No corner handles, no ready-made animations, no free colour or background colour choice, no title presets; the typefaces are Apple's four system designs, not a font library | Handles, entry/exit/looping animations, colour picker, title presets, licensed fonts | Tested, including Marathi text in the exported file |
| Music | Music, sound effects, recorded, songs; add at the playhead; trim | Audio from Files; voice-over recording; trim, move, volume, fades, music dips under voice | No built-in music or effects library; no preview before adding | An audio browser. A library needs licensed content: your decision | Tested (mix checked in the exported file) |
| Export | Resolution, frame rate, bitrate, size estimate, share | 480p to 4K, 24/25/30/60, H.264 or HEVC, MP4 or MOV, progress, cancel, save to Photos, share sheet, free-space check | No bitrate choice; no size estimate; no 1440p or 50 fps; no time remaining | Bitrate, estimate and time remaining need the export rewritten on a lower-level writer | Tested (size, length, frame rate, sound read back from the file) |
| Watermark | Added unless the user pays | None. No account, no payment | None | None | Tested (pixel checks on exports) |

## 2. Your brief, section by section

| Area | Current implementation | Gap | Test status |
|---|---|---|---|
| Home: new project, recent projects with pictures, name, length, date, rename, duplicate, search, delete, sort, settings | All present | None | Tested |
| Home: templates, trending, asset library, tutorials, recent exports | Twelve creator presets only | Not built. Templates and assets need content and a licensing decision | Not built |
| Project recovery | Every edit is saved at once, and the file is replaced in one step so a crash cannot leave half a file | A project file that is damaged anyway is counted and reported but cannot be repaired; no backup copy, no recovery screen | Tested (saving and reopening; damaged files are reported) |
| Landscape workspace | New: side strip (back, play, undo, redo), large preview, tool panel that hides, full-screen preview, full-width timeline | Panels hide but cannot be dragged to a size | Tested on small, standard and large iPhones |
| Portrait editor | Preview, transport, timeline, selected-item controls, all ten tools on screen | None | Tested on small, standard and large iPhones |
| Tool dock: media, layers, audio, voice, text | Add menu, Text, Voice | Camera, effects, stickers, handwriting, an AI menu are not built | Tested for what exists |
| Timeline: main video, video on top, photos, text, audio, voice | All present, colour-coded, with pictures on clips | Time ruler and waveforms added 22 December; lock, mute and hide per row added 23 December. No vertical scrolling | Tested |
| Timeline: zoom, scrub, drag to move, trim handles, reorder | Pinch zoom, scrub, drag titles and audio, trim handles, Earlier/Later to reorder | Ends now snap to the playhead, joins and other items while dragging (scrubbing does not snap). Clip reorder is by button, not drag | Tested (pinch never operated; snapping tested as a rule, not by dragging) |
| Clip tools: trim, split, cuts at the playhead, freeze, duplicate, delete, extract audio, reverse, fit/fill, zoom, turn, mirror, speed, speed curve, colour, nine filters, green screen, Pan & Zoom with Start and End positions | All present | Replace media, opacity for the main clip, blending modes, masks are not built | Tested, most in the exported file |
| Layers: position, size, angle, opacity, length, order, keyframes, duplicate, delete | All present for text, photos and video on top | Stickers, handwriting, animated PNG; alignment guides and snapping | Tested |
| Picture: brightness, contrast, saturation, exposure, warmth, tint, sharpness | Seven adjustments and nine filters | Highlights, shadows, vignette, LUT files, edge refinement, motion tracking, stabilisation | Tested in the exported file |
| Audio: trim, volume, fades, ducking, extract, voice-over | All present | Split of audio clips, volume envelopes, equaliser, noise reduction, voice enhancement, audio speed, live monitoring | Tested |
| Asset store | None | Not built. Needs content, hosting and licences: your decisions | Not built |
| AI tools | Captions from speech and silence removal, both on the phone | Subtitles in other languages, reframing, background removal without green screen, object removal, style effects, enhancement, voice clean-up, scene detection, highlights | Captions cannot run in a simulator: built, untested by hand. Silence removal: tested |
| Look: midnight blue, teal accent, light and dark | New colours in this round | Custom icon set; the app icon is still a placeholder | Tested (screens checked by screenshot) |
| Accessibility | VoiceOver labels and actions, large text, Apple's automated audit | Largest text sizes are cramped in the editor | Tested |

## 3. What already works well and was left alone

Project storage and format upgrades, the renderer (preview and export share one code path, so they match), undo and redo, the portrait layout, export, voice-over, and the test suite itself.

## 4. Order of work I recommend

1. Real-iPhone testing through TestFlight. Everything above is simulator evidence. Build 1.0.0 (3) reached TestFlight on 23 December; it has not been installed yet.
2. Timeline depth: done (time ruler, snapping, waveforms, tap-the-join transitions on 22 December; row lock, mute and hide on 23 December).
3. Text: handles, ready-made animations, colour picker, title presets, more fonts.
4. Export: bitrate, size estimate, time remaining.
5. Audio: split, envelopes, equaliser, noise reduction.
6. Stickers, handwriting, blending, masks, opacity on the main clip.
7. Asset library and templates, once the licensing and hosting questions are answered.
8. Further AI tools, each with its dependency and cost stated first.
