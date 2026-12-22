# Changelog

## 1.0.0 (not released)

Written in five phases on 21 December 2026. Nothing has been published.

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
