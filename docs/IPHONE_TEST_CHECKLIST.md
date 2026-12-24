# Tests on a real iPhone

None of this has been done. A simulator on a build machine says nothing reliable about speed, heat, battery, the microphone or 4K. Write the result beside each line, with the iPhone model and iOS version.

iPhone model: ________  iOS version: ________  Date: ________

## First run

- [ ] The app installs and opens to the empty project list.
- [ ] Create a 9:16 project from the Reels preset.
- [ ] Add three videos from Photos, filmed on this phone, including one filmed upright and one sideways. All appear the right way up.
- [ ] Add a video from Files.
- [ ] Add a 4K video. Add a slow-motion video. Add a video filmed in HDR (it should play; colours are converted to standard range).

## Editing by hand

- [ ] Scrubbing the timeline: the picture follows the finger without stutter.
- [ ] Pinch to zoom the timeline in and out.
- [ ] Drag each yellow clip edge to trim. Easy to grab? Accurate?
- [ ] Split, delete, duplicate, move earlier and later. Undo and redo each.
- [ ] Adjust: speed, fill, zoom, turn, mirror, filter, each colour slider, transition. Pan/Zoom: pinch, drag, unlink, End, Apply, split.
- [ ] Add a title in Marathi with joined letters and matras. It looks the same in the export as in the preview.
- [ ] Drag, pinch and rotate the title on the preview with two fingers.
- [ ] Keyframes: set two, play, the title glides.
- [ ] Add a photo, put it behind the video, remove green from a clip filmed against a green cloth. Note how clean the edge is.
- [ ] Rotate the phone to landscape while editing.

## Sound

- [ ] Add music from Files. Volume, mute, fades.
- [ ] Voice-over: the permission question appears once; recording starts; the video plays silently; Stop puts the recording on the timeline in the right place.
- [ ] Voice-over with wired earphones, and with Bluetooth earphones.
- [ ] A phone call or alarm arrives during a recording: the recording ends cleanly and is kept.
- [ ] Refuse the microphone, then tap Voice: the message explains where to allow it.
- [ ] Lower under voice: the music dips while the voice-over plays.
- [ ] Separate the sound from a clip. Cut out silences from a clip where someone pauses.
- [ ] Captions: which languages are listed? Try Marathi, Hindi and English speech. Note how many words are wrong in a 30-second clip.

## Export

- [ ] 1080p H.264: time taken for a one-minute video: ______
- [ ] 4K HEVC: time taken for a one-minute video: ______ (or the message shown if refused)
- [ ] 60 fps export of 60 fps footage.
- [ ] The finished file plays in Photos, and looks and sounds like the preview.
- [ ] Sound and picture stay in step to the end of a five-minute video.
- [ ] Cancel an export half-way; start another.
- [ ] Send the app to the background during an export and come back.
- [ ] Lock the phone during an export.
- [ ] Share to WhatsApp and to Files.
- [ ] Refuse the Photos permission, then tap Save to Photos: the message explains what to do.

## Stress

- [ ] A ten-minute project with twenty clips: still responsive?
- [ ] Export a ten-minute video. Is the phone hot afterwards? Battery used: ______ %
- [ ] With the phone nearly full, start an export: it refuses with a clear message instead of failing half-way.
- [ ] Force-quit the app in the middle of editing and reopen: the project is as it was after the last edit.
- [ ] Use the app for twenty minutes without a crash.

## Accessibility

- [ ] VoiceOver: every button says what it is. A clip can be trimmed from the Actions rotor.
- [ ] Largest text size in Settings: nothing important is cut off.
- [ ] Reduce Motion and Increase Contrast switched on: the app is still usable.

## Added in the release candidate

- [ ] Add a video on top from Photos. Move, pinch and turn it on the preview. Does it stay in step with the main video while playing?
- [ ] Add a video on top that was filmed upright. Is it the right way up?
- [ ] Play a clip backwards (a real clip with speech, 20 s or so). How long did it take? ______ s. Is the picture smooth and the sound backwards, in step?
- [ ] Play backwards a clip filmed in HDR. Does it look different from the forward clips beside it?
- [ ] Leave the editor while a backwards copy is being made, then come back: nothing broken, no stray clip.
- [ ] Hold a frame on a real clip: the still is exactly the frame you saw, and stays still for its whole length.
- [ ] Hold a frame on a screen recording: same check.
- [ ] Speed: choose "Slow in the middle" on a clip with speech. Smooth, and the voice keeps its pitch?
- [ ] Make captions on a clip whose speed changes: do the words appear when they are spoken?
- [ ] Turn the phone on its side: side strip, video, tools and timeline all visible; hide the tools; preview on the whole screen; back again.
- [ ] Select a clip, open the scissors menu: remove what comes before the playhead, then undo.
- [ ] New project in 21:9, 4:3 and 3:4: preview and exported file have that shape.

## Added in build 1.0.0 (8): Edit Doctor, versions, Private Studio

Use a real project with clips filmed on the phone.

- [ ] Edit Doctor (stethoscope, top of the editor) on a project of five or more real clips. How long before the list appears? ______ s
- [ ] Does it call any clip "dark" that looks fine to you, or miss one that is plainly too dark? Note which.
- [ ] Does it say any sharp clip "may be out of focus"? Note which.
- [ ] Put a title at the very bottom of a 9:16 project. Edit Doctor lists it; "Move it inside" moves it; Undo puts it back.
- [ ] Add a wide video to a 9:16 project. Edit Doctor lists the bars; "Fill the frame" removes them.
- [ ] Mute every clip. Edit Doctor says the video has no sound.
- [ ] A clip recorded with shouting or loud music close to the microphone: is distorted sound reported?
- [ ] "Show me" on any finding: the sheet closes and the right clip or title is selected.
- [ ] Export a project. The finished sheet says "Checked". Play the saved video: is it really right?
- [ ] Home screen, hold a project, "Versions for other platforms…". Make a Reel and a square version of a 16:9 project. Both appear; the original is unchanged.
- [ ] Open the Reel version. Is the important part of the picture in frame? If not, Pan/Zoom moves it.
- [ ] Are the titles in the Reel version readable and inside the dashed area?
- [ ] Export the Reel version and look at it in Photos.
- [ ] Settings, Private Studio: do the three permission lines match iPhone Settings? Change one in iPhone Settings and come back: does the line change?
- [ ] "Projects and their videos" shows a believable size.
- [ ] Settings, Privacy policy: readable; nothing cut off.
- [ ] Aeroplane mode on: does everything above still work?
- [ ] The new screens in dark appearance and at a large text size: anything unreadable or cut off?
