# Release notes: Nirvaish Studio 1.0.0, release candidate

22 December 2026. For testing only; not published anywhere.

## New on 24 December 2026 (TestFlight build 1.0.0 (8))

- **Edit Doctor.** The stethoscope button in the editor looks your project over before you export: missing files, too little free storage, titles outside the safe area, pictures that leave bars, black or dark clips, and sound that is missing, cut off, silent, paused or uneven. "Show me" goes to the item. Three fixes take one tap, and Undo takes each back.
- **Export check.** When an export finishes, the sheet says whether the file has the size, length, frame rate and sound you asked for.
- **Versions for other platforms.** Hold a project on the home screen to make separate projects for YouTube, Shorts, Reels, WhatsApp Status, square and portrait posts. The original is not changed.
- **Private Studio.** In Settings: where your work is kept, the two ways a video leaves the app, what the iPhone lets the app use, and the room used. The privacy policy can be read in the app.
- **Remove unreadable projects** from Settings.
- **Safer project files** and other fixes from a security review.
- **Darker grey labels** (this part was already in build 7).

Tested in simulators only. Things to try on the iPhone are in `docs/IPHONE_TEST_CHECKLIST.md`.

## New since the Phase 5 build

- **Video on top of video.** Add any number of videos above the main one. Each can be moved, resized, turned, faded, keyed against green or blue, animated with keyframes, and has its own volume.
- **Play backwards.** A clip can be turned to play backwards, sound included, and turned forwards again.
- **Hold a frame.** The frame at the playhead becomes a still of 1 to 30 seconds.
- **Changing speed.** Speed up, slow down, slow in the middle, fast in the middle, or set five points yourself.
- **Cuts at the playhead.** With a clip selected, the scissors menu removes what comes before or after the playhead.
- **Three more shapes.** 3:4, 4:3 and 21:9 beside 16:9, 9:16, 1:1 and 4:5.
- **A workspace for the phone on its side.** Controls in a strip at the left, the video beside a panel of tools, the timeline across the full width. The tools can be hidden and the preview can take the whole screen.
- **All ten tools on screen in portrait** on every iPhone size, in one row or two.
- **New colours.** Teal on midnight blue in dark mode; the editor follows the phone's light or dark setting like the first screens.
- **Title lettering.** Four typefaces, slanted letters, left/centre/right, an outline, and spacing between letters and lines.

## Fixed

- Turning a clip with sound backwards could stall for minutes and then fail. It was seen in one test run in four.

See the table in `Release_Readiness_Report.md`.

## Not in this build

No installable file: the app is unsigned. See `Installation_Guide.md`.
