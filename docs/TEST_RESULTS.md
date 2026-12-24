# Test results

All results are from GitHub's hosted Mac (macos-15, Xcode 16.4) in iPhone simulators. None is from a real iPhone.

## Latest: run 51148078100, 23 December 2026

Row lock, mute and hide, and the glass look.

| Step | Device | Result |
|---|---|---|
| Build the app and tests (Debug) | iPhone Air simulator | Passed |
| Unit, export, edge-case and speed tests | iPhone Air | 218 of 218 passed |
| UI tests | iPhone Air | 22 of 22 passed |
| Layout tests | iPhone SE (3rd generation) | 2 of 2 passed |
| Layout tests | iPhone 17 Pro Max | 2 of 2 passed |
| Release archive for a real iPhone, unsigned | generic iOS device | Archive succeeded |

## Light and dark editor (23 December 2026, run 51323484528)

The simulators run in light mode, so every editor screenshot of this run shows the light editor. The dark editor was not looked at in this run.

| Check | First attempt | Attempt 5 (same commit) |
|---|---|---|
| Unit tests | 276 of 276 | 276 of 276 |
| UI tests, iPhone Air | 23 of 23 | 23 of 23 |
| Pan & Zoom UI tests, recorded | 3 of 3 | 3 of 3 |
| Layout tests, iPhone SE (3rd generation) | 3 of 3 | 3 of 3 |
| Layout tests, iPhone 17 Pro Max | 2 of 3 | 3 of 3 |
| Unsigned Release archive | succeeded | succeeded |

- The one failure: `LayoutTests.testPanZoomPanelInPortraitAndLandscape` on the large iPhone, in landscape. The test tapped "More" and the extra controls did not open (the button still read "Show the extra controls"). The same commit passed when run again. The cause was not found; it is listed in KNOWN_ISSUES as an unexplained intermittent failure, and the test was not changed.
- Attempts 2 to 4 were runs to which GitHub assigned no Mac; no step ran in them.
- Accessibility check: 143 remarks, up from 104 in the dark editor. Most are text contrast on grey secondary labels over light panels.
- Signed build 1.0.0 (6) was uploaded to TestFlight on 23 December 2026 (run 51374386164, "Upload succeeded"). The owner installed it and reported the editor is light on their iPhone.
- Not covered: measurements on a real iPhone, the dark editor after this change, outdoor readability.

## Pan & Zoom (23 December 2026, run 51257331903)

| Step | Device | Result |
|---|---|---|
| Unit, export, edge-case and speed tests | iPhone Air | 276 of 276 passed |
| UI tests | iPhone Air | 23 of 23 passed |
| Pan & Zoom UI tests, screen recorded | iPhone Air | 3 of 3 passed |
| Layout tests | iPhone SE (3rd generation) | 3 of 3 passed |
| Layout tests | iPhone 17 Pro Max | 3 of 3 passed |
| Release archive, unsigned | generic iOS device | Archive succeeded |

The run before it (51247736384) passed the same unit tests and failed one layout test on all three sizes: in landscape the panel swapped to a scrolling copy when More was tapped and the copy opened closed. The panel now always scrolls while Pan & Zoom is open. No check was changed.

What the export tests measure: a patterned source with a white box is exported and the box is found again in the frames, so zoom and position are read from the finished video (zoom in, zoom out, linked, pan, split segment at 1080p; pace, a section of the clip, extra positions, a changed speed and a photo at 720p; no edge showing in 9:16, 1:1, 4:5, 4:3 and portrait media in 16:9; Fit mode bars).

Not covered: 4K was compared as placement arithmetic against 720p and 1080p, never encoded. Reversed clips with Pan & Zoom are covered in the rules, not in an exported file. Pan & Zoom together with a transition, a filter or mirroring was not exported together in one test. Reduce Motion and haptics were not observed. Working out one frame's placement took 1.3 microseconds in the simulator; nothing was measured on a real iPhone. The audit lists 30 contrast remarks on the Pan & Zoom screen, 104 in all.

## Earlier runs

The run before that (51120192238, row controls only) passed 215 of 215 unit tests and failed one of 22 UI tests: the new row test scrubbed to "about 1.2 s" and expected a picture that starts at 1.0 s. Drags land about a quarter of a second short (this run aimed at 2 s and stopped at 1.75 s), so the test now aims at the middle of the time both layers share and reports the playhead if it fails. No check was removed.

**Accessibility audit got worse with the glass look: 120 remarks, up from 95 in the run before it.** "Contrast failed" went from 34 to 69, mostly small grey text on frosted sheets, cards and panels. In response the sheets went back to a solid background and the panels and cards were given more of their own colour over the blur. That change was measured in run 51160263205 (commit 1c2289b): 218 of 218 unit tests, 22 of 22 UI tests, layout tests 2 of 2 on the small and the large iPhone, archive made. The audit came down to 110 remarks ("Contrast failed" occurrences: 86 before the glass look, 164 with it, 130 after the change). Still failing where they passed before: the tool row labels in the editor, the timecode, the picture clip's name, the date line on project cards and three lines in Settings.

Not exercised: locking an overlay or sound row by test on screen (the rules are unit-tested), Reduce Transparency, Increase Contrast and Reduce Motion (the code paths exist; no test switches them on), and how the blur costs on a real iPhone.

## Signed build and TestFlight, 22 and 23 December 2026

Workflow "Signed build for TestFlight", from branch `testflight` (the timeline commit 889671d plus the workflow fix; it has neither the row controls nor the glass look).

| Run | Result | Cause |
|---|---|---|
| 51128069645 | Failed at archive | Signing the archive asked for a development profile; Apple makes none for a team with no registered device. Fixed: archive unsigned, sign at export |
| 51139001006 | Failed at signing | "Cloud signing permission error": the API key had the App Manager role. Cloud signing needs Admin |
| 51145765448 | **Succeeded** | Archive, App Store signing and upload. Build 1.0.0 (3) processed in TestFlight and was added to an internal group |

| 51178042201 | **Succeeded** | From main at 1c2289b (row controls and glass look). Archive, signing and "Upload succeeded"; build 1.0.0 (4) |

No install on a real iPhone has been recorded yet.

## Run 51014695801, commit 5110e64 (after rc3), 22 December 2026

Timeline work: time ruler, snapping, waveforms, a transition button on every join.

| Step | Device | Result |
|---|---|---|
| Build the app and tests (Debug) | iPhone Air simulator | Passed |
| Unit, export, edge-case and speed tests | iPhone Air | 197 of 197 passed |
| UI tests | iPhone Air | 21 of 21 passed |
| Layout tests | iPhone SE (3rd generation) | 2 of 2 passed |
| Layout tests | iPhone 17 Pro Max | 2 of 2 passed |
| Release archive for a real iPhone, unsigned | generic iOS device | Archive succeeded |

App size 1,960 KB. Twelve sample exports measured, same lengths and sizes as rc3. Accessibility audit: 99 remarks (96 at rc3); the new ones include "hit area is too small" for the time ruler, which is a display, not a control.

The run was attempted three times. The first two were cancelled by GitHub after 15 minutes with no Mac assigned and no step run; they say nothing about the app.

What this run did not do: drag an item onto an edge to see it snap, move the transition length slider, or press "Use on every join" (the demo project has one join, so the button is not shown).

## Run 50983402359, commit 31c76f3 (tag rc3-ios), 22 December 2026

| Step | Device | Result |
|---|---|---|
| Build the app and tests (Debug) | iPhone Air simulator | Passed |
| Unit, export, edge-case and speed tests | iPhone Air | 174 of 174 passed |
| UI tests | iPhone Air | 20 of 20 passed |
| Layout tests | iPhone SE (3rd generation) | 2 of 2 passed |
| Layout tests | iPhone 17 Pro Max | 2 of 2 passed |
| Release archive for a real iPhone, unsigned | generic iOS device | Archive succeeded |

Release checks: app size 1,856 KB; privacy manifest present; no mention of the test hook in the app binary; version 1.0.0 (1); minimum iOS 18.0; three permission descriptions present.

Sample videos, measured by macOS's own tools outside the app:

| File | Length | Size | Frame rate | Sound |
|---|---|---|---|---|
| Marathi title, 720p | 2.00 s | 1280 x 720 | 30 | none |
| Colour and framing, square | 6.00 s | 720 x 720 | 30 | none |
| Animated picture | 2.00 s | 1280 x 720 | 30 | none |
| Music dips under voice | 4.00 s | 1280 x 720 | 30 | 4.00 s |
| Everything on, 1080p | 5.50 s | 1920 x 1080 | 30 | none |
| Still frame (2 s clip plus 2 s still) | 4.00 s | 1280 x 720 | 30 | none |
| Speed change | 1.87 s | 1280 x 720 | 30 | none |
| Clip backwards | 2.00 s | 1280 x 720 | 30 | none |
| Video on top | 3.00 s | 1280 x 720 | 30 | none |
| Portrait, 480p | 1.00 s | 480 x 854 | 30 | none |
| Cinema 21:9, 480p | 1.00 s | 1120 x 480 | 30 | none |
| Outlined title, 720p | 2.00 s | 1280 x 720 | 30 | none |

What the pictures in those files show (colours in the right place at the right time) is checked by the export tests, which read pixels back; the table above is only the independent measurement of length, size and rate.

Apple's accessibility check: 96 remarks across eight screens, mostly contrast of secondary text and text that stops growing. Listed in the run's summary; not fixed.

Earlier runs of this round: 50950709309 did not compile; 50953108888 compiled with 8 unit and 1 on-screen failure (test faults, see `RELEASE_READINESS.md`); 50960379988 passed everything (164 unit, 18 on-screen); 50962980555 (rc1-ios, 9c1e43b) added the review fixes and passed everything (166 unit, 18 on-screen); 50967067392 added the workspace and had one on-screen failure (a test fault, see `RELEASE_READINESS.md`); 50972904046 (rc2-ios, 7f56086) passed everything (170 unit, 20 on-screen); 50976042933 added title lettering and had one unit failure, the backwards-copy stall (an app fault, since fixed); 50982361605 passed with the fix.

## Phase 5: run 50882362261, commit bc5f3d5, 22 December 2026

| Step | Device | Result |
|---|---|---|
| Build the app and tests (Debug) | iPhone Air simulator | Passed |
| Unit, export, edge-case and speed tests | iPhone Air | 133 of 133 passed |
| UI tests | iPhone Air | 14 of 14 passed |
| Layout tests | iPhone SE (3rd generation) | 2 of 2 passed |
| Layout tests | iPhone 17 Pro Max | 2 of 2 passed |
| Release build for a real iPhone, unsigned | generic iOS device | Compiled |

Release build checks: app size 3,780 KB; privacy manifest present; no mention of the test hook in the app binary; version 1.0.0 (1); minimum iOS 18.0; three permission descriptions present.

## Timings (simulator on a shared build machine)

These vary a lot between runs and are not a guide to speed on a phone. The 1080p export took 5.2 s, 14.3 s and 9.8 s in three runs of the same test.

| Measurement | Latest run |
|---|---|
| Export 5.5 s at 1080p with looks, slow move, transition and animated title | 9.8 s (1.8 s per second of video) |
| Export 30 clips of 0.2 s at 480p | 1.9 s |
| Assemble the preview of 60 clips with 29 transitions | 0.09 s |
| Save a project with 500 clips and 200 titles | 0.06 s |
| Open the same project | 0.04 s |
| 1000 edits, then 100 undo and 100 redo | 0.05 s |
| 16 timeline pictures from a 720p clip, first time | 0.22 s |
| The same pictures from the cache | 0.001 s |

Not measured anywhere: memory, heat, battery, frame rate during playback, 4K, long exports.

## Accessibility audit

Apple's automated audit runs on eight screens and reports; it does not fail the build. First run: 125 items. Latest: 96.

Fixed after the first run: orange text too pale on light backgrounds; tap areas of undo, redo and the guide button too small; speed buttons with no spoken name; timeline items exposing unlabelled parts; a hint cut off.

What remains, by kind:

| Kind | Count | My reading |
|---|---|---|
| Dynamic Type partly unsupported | 34 | Mostly the editor: timeline labels and tool labels use fixed small sizes so the timeline fits. A real limitation at large text sizes |
| Contrast failed or nearly passed | 33 | Mostly grey secondary text, dimmed disabled buttons and text over the video. Some are worth another pass |
| Text clipped | 13 | Includes the search field and system pickers; "Blank project" at large text is a real one |
| Other | 16 | Small tap areas on timeline labels, file names read as not human-readable, two unnamed elements in the Adjust sheet |

Not tested: VoiceOver used by a person.

## History of Phase 5 runs

| Run | Commit | Outcome |
|---|---|---|
| 50862493059 | 336ea2e | Build failed: one view too long for the Swift type-checker |
| 50866493889, first attempt | a later commit | GitHub had no Mac free; cancelled after 15 minutes, nothing ran |
| 50866493889, re-run | same | 133 unit tests passed; 10 of 14 UI tests passed; screenshots lost to a bad file name |
| 50876152198 | 7a2388d | 13 of 14 UI tests passed; first screenshots; layout faults found |
| 50882362261 | bc5f3d5 | Everything passed |

## Faults found by running the app, and fixed

- Project card pushed off the left edge of the home screen by its thumbnail.
- Delete tool off screen on a standard iPhone.
- "Recording" label wrapped onto two lines.
- Export format name cut short.
- Orange text unreadable in the light theme.

Earlier phases: see `docs/STATUS.md`.
