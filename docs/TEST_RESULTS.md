# Test results

All results are from GitHub's hosted Mac (macos-15, Xcode 16.4) in iPhone simulators. None is from a real iPhone.

## Latest: run 50882362261, commit bc5f3d5, 22 December 2026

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
