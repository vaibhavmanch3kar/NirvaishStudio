# Changelog

## 1.0.1 (not released)

The first update after the App Store release. Version number raised from 1.0.0 to 1.0.1 on 28 December 2026; no other code change. Compared with the released build 9 it adds one thing: a tap on the timeline stops the video there (described under 1.0.0 below, first shipped to TestFlight as build 10). Uploaded to TestFlight as build 11 by run 52286349267 on 28 December 2026; not yet submitted for review.

## 1.0.0 (build 9 released on the App Store, 28 December 2026)

Written in five phases on 21 December 2026. Build 9 was approved by Apple on 27 December 2026 and released by the owner on 28 December 2026. Build 10 (tap to stop) is on TestFlight only.

### A tap on the timeline stops the video there (26 December 2026)
Build 10, uploaded to TestFlight by run 51958307355 from commit 057d730. Not in build 9, which is the build with App Review. The owner installed build 10 on their iPhone on 27 December 2026 and reported that tap to stop works (no measurements taken).
- While the video plays, tapping a clip, title, photo or sound on the timeline now stops the video at the tapped moment and selects that item. Tapping an empty part stops it there with nothing selected. Before, the tap only selected the item and the video kept playing.
- With the video still, a tap works as before: it selects the item, and a second tap lets go of it.

### Build 9 (24 December 2026)
Uploaded to TestFlight by run 51641573190 from commit 5418d2d.
- The privacy policy inside the app now matches the published one: it names the publisher, says the camera, location, contacts and tracking are never asked for, and says what happens to a message sent through the support page.
- New app icon in the app's own colours.
- Edit Doctor's focus limit was tried on real video and left as it was; its behaviour is unchanged.

### Edit Doctor, MultiPublish, Private Studio and the release review (24 December 2026)
- **Edit Doctor** (stethoscope button in the editor) looks the project over before export: missing files, too little free storage, titles outside the safe area, pictures that leave bars, black or dark clips, a clip that may be out of focus, and sound that is missing, cut off, silent, paused or uneven. "Show me" goes to the item. Three fixes (move a title inside, fill the frame, brighten) are each one step that Undo takes back.
- After an export, the sheet says whether the finished file has the size, length, frame rate and sound that were asked for.
- **Versions for other platforms** (hold a project on the home screen) makes separate projects for YouTube, Shorts, Reels, WhatsApp Status, square and portrait posts. The original is not changed.
- **Private Studio** (Settings) shows where your work is kept, the two ways a video leaves the app, what iOS currently allows the app to use, and the room used. The privacy policy can be read in the app.
- Settings can remove projects that can no longer be read.
- From the security review: a copied project can no longer share an id with its original; file names inside a project file are checked; absurd times in a damaged file no longer crash the app; leftover working files are cleared at launch; the build fails if networking code is added to the app; the build workflows are read-only and pinned to exact versions.
- Grey labels were darkened for contrast (TestFlight build 7).

### Editor follows the phone's light or dark setting (23 December 2026)
- The editor was always dark, whatever the phone or the app's Appearance setting said, so it turned black after the light first screens. Its backgrounds, panels, tool rows, timeline, icons and labels now have a light and a dark colour and follow the same setting as the project list.
- The area behind the video stays black, and clips keep their own colours with white labels.
- In dark mode the editor keeps the midnight-blue colours it had before.

### Pan & Zoom (23 December 2026)
- A Pan/Zoom tool for the selected clip on the main video row, with a Start and an End position. Each shows the whole picture with a rectangle round the part on screen there; tapping one moves the playhead to the clip's first or last frame.
- Pinching and dragging on the preview frame the clip itself, about the point under the fingers, and stop at the picture's edge so no gap opens.
- A link button: linked, the clip holds one framing; unlinked, the picture moves from Start to End over the clip's own length, however long, trimmed or fast the clip is.
- Under More: the zoom as a slider, nine ready-made moves, four paces (steady, slow start, slow finish, both), the part of the clip the move takes, swap, reverse, copy and paste, and extra positions between Start and End.
- Apply, Cancel, and Reset for Start, End or everything. Undo and Redo step through the changes while the panel is open; Apply is one step afterwards.
- A split keeps the picture exactly where it was on both sides of the cut, and each segment then has its own settings. Holding a frame takes the framing of its moment.
- A photo can be added as a clip on the main video row (Add, "Photo as a clip"), four seconds long to begin with, and panned and zoomed like any clip.
- The old "Slow move" switch in Adjust is replaced by this tool. Projects saved with it open unchanged (project format 7).

### Glass look (23 December 2026)
- A gradient backdrop, translucent timeline, tool rows and landscape panels, cards on the project list, gradient Export and New project buttons, a glow on the selected clip.
- Buttons give under the finger; the landscape tool panel slides.
- Blur is never laid over the video. Reduce Transparency, Increase Contrast and Reduce Motion are honoured.
- Sheets keep a solid background: frosted sheets failed more contrast checks.

### Timeline rows (23 December 2026)
- Every row has a button at its left end: lock, mute, and for layer rows hide.
- A hidden or muted row is left out of the preview and of the export, and the export sheet says so.
- A locked row cannot be changed, and new or moved items keep off it.

### TestFlight (23 December 2026)
- The signed-build workflow archives unsigned and signs at export. Build 1.0.0 (3) was uploaded.

### Timeline (22 December 2026, after release candidate 3)
- A time ruler above the timeline that adapts to the zoom.
- Ends of clips, titles and sound catch on the playhead, joins and other items while dragging.
- Loudness bars on sound clips and on video clips that have sound.
- A button on every join opens the transition sheet; one transition can be put on every join.

### Release candidate 3 (22 December 2026)
- Titles: four typefaces, slanted, left/centre/right, outline, letter and line spacing.
- Fixed: turning a clip with sound backwards could stall (seen once in four builds).

### Release candidate: layers, timing, workspace (22 December 2026)
- Video on top of video; play backwards; hold a frame; speed that changes across a clip.
- Cuts at the playhead; 3:4, 4:3 and 21:9 shapes.
- A workspace for the phone on its side; all tools on screen in portrait on every size.
- Teal on midnight blue.
- Twelve faults fixed after a review of the new code and the failed runs; see `docs/RELEASE_READINESS.md`.
- The build keeps sample exports and measures them outside the app, makes an unsigned archive, and has a signed TestFlight workflow waiting for credentials.

### Phase 5: testing and release preparation
- UI tests that launch the app in a simulator and use it, on three screen sizes, with screenshots.
- Apple's automated accessibility audit on each main screen.
- Tests for awkward projects and files, and timings of the heavy operations.
- Clips, titles and audio can be trimmed and moved through VoiceOver actions, not only by dragging.
- The export screen warns when the phone is hot.
- App icon, privacy manifest, export-compliance key, version 1.0.0.
- The build machine also compiles the Release configuration for a real iPhone.

### Phase 4: animation, green screen, sound tools, captions
- Keyframes on titles and photos; titles and photos behind the video.
- Green and blue screen on clips and photos; slow move across a clip.
- Music lowers under voice; separate a clip's sound; cut out silences.
- Captions from speech, on the phone only.

### Phase 3: speed, framing, colour, transitions, voice-over, presets
- Clip speed, fit and fill, zoom, turn, mirror.
- Nine colour filters and seven adjustments; six transitions.
- Voice-over recording; twelve creator presets; guide lines.

### Phase 2: titles, photos, extra sound
- Titles and photos over the video; added audio with volume and fades.
- Rows for titles, photos and audio on the timeline.

### Phase 1: projects, one video track, export
- Projects saved after every edit; import from Photos and Files.
- Trim, split, duplicate, reorder, delete, volume, undo and redo.
- Export to MP4 or MOV, H.264 or HEVC, 480p to 4K.
