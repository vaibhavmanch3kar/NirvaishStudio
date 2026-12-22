# Release readiness report

22 December 2026. The release candidate is commit 31c76f3 (tag `rc3-ios`), checked by run 50983402359 on GitHub's Mac. It replaces `rc2-ios` (7f56086, run 50972904046), which passed everything but could stall when turning a clip with sound backwards; rc3 fixes that and adds title lettering. An earlier candidate, `rc1-ios` (9c1e43b, run 50962980555), also passed everything; rc2 adds the landscape workspace, three canvas shapes, cuts at the playhead and the new colours.

## Recommendation: NO-GO for release. Ready for its first real-iPhone test once it can be signed.

The app compiles, and every automated test passes in simulators. It has **never run on a real iPhone and cannot be installed on one today**, because there is no Apple Developer account to sign it with. Until a person has used it on a phone, it should not be called release quality.

## Update, 23 December 2026

An Apple Developer membership now exists (team XP7ZF84FSW), the identifier `com.nirvaish.studio` is registered, the app record exists in App Store Connect and the four GitHub values are set. Run 51145765448 signed the timeline build and uploaded it: **build 1.0.0 (3) is in TestFlight** for an internal tester. Run 51178042201 uploaded build 1.0.0 (4), which adds the row controls and the glass look. The statements below about signing date from rc3. The recommendation stands: no release until a person has used it on a real iPhone, which has not happened yet.

The API key must have the Admin role; App Manager cannot sign in the cloud.

## Numbers (run 50983402359)

| | |
|---|---|
| Test runs executed | 198 |
| Passed | 198 |
| Failed | 0 |
| Skipped or disabled | 0 |

That is 174 unit, export and edge-case tests, 20 on-screen tests on the standard iPhone, and the 2 layout tests run again on a small and on a large iPhone.

| Check | Result |
|---|---|
| Debug build | Compiled |
| Release archive for a real iPhone | Compiled (unsigned) |
| iPhone Air simulator (standard) | 20 of 20 on-screen tests passed |
| iPhone SE 3rd generation (small) | 2 of 2 layout tests passed |
| iPhone 17 Pro Max (large) | 2 of 2 layout tests passed |
| Twelve exported sample videos, measured by macOS outside the app | Length, size and frame rate as expected for all twelve |
| Code signing | **Not done. No Apple Developer account.** |
| Installable .ipa | **Not produced.** |
| Physical iPhone | **Not tested.** |

## Problems found in this round, and what happened to each

| # | Problem | Kind | Outcome |
|---|---|---|---|
| 1 | The app did not compile after the four new features (an initialiser used `self` too early) | App | Fixed |
| 2 | Seven export tests failed: the simulator could not write the test video my test built | Test | Fixed: the test videos are now made the way the passing ones are. The tests were not weakened |
| 3 | A project-format test looked for clips in the wrong place in the file | Test | Fixed |
| 4 | A speed test read a length label that is rounded to whole seconds | Test | Check moved: the exported file's length is measured instead |
| 5 | Four layout tests failed on the standard iPhone because the test asked the wrong object for the screen size | Test | Fixed in the test; the layout itself was right |
| 6 | A still frame could show a second picture part-way through on footage whose frames are not evenly spaced | App | Fixed. **Not proven**: the test videos have evenly spaced frames, so only a real clip can confirm it |
| 7 | Cutting a clip whose speed changes moved the footage inside it by up to a quarter of a second | App | Fixed, with a test |
| 8 | Captions on a clip whose speed changes were placed up to 1.5 s out | App | Fixed. The time mapping is tested; captions themselves cannot run in a simulator |
| 9 | Leaving the editor while a clip was being turned backwards could overwrite later edits and leave a stray file | App | Fixed: the copy is abandoned on leaving and only moved into the project when whole. No automated test |
| 10 | Turning a clip backwards could stall for five minutes when its sound was shorter than its picture | App | Fixed by padding with silence and closing the sound track early. No automated test |
| 11 | Turning a long clip backwards held its sound in memory three times over | App | Reduced, and limited to ten minutes at a time. Memory was not measured |
| 12 | "Hold the frame" pressed at the very end of a clip could freeze the next clip instead | App | Fixed. No automated test |
| 13 | Backwards copies of HDR video are 8-bit | App | **Not fixed.** Listed in known issues |
| 14 | A build waited over ten minutes because GitHub had no Mac free | Infrastructure | Cancelled and restarted; not an app fault |
| 15 | The test of the new cut menu failed on the standard iPhone: the test tool misjudges that phone's screen width and refused to tap near the edge | Test | The test now checks the button is on screen and taps it by position |

| 16 | Turning a clip with sound backwards stalled for five minutes in one build out of four: the copy waited for the file writer to take picture while the writer waited for sound | App | Fixed in rc3: sound is offered whenever the writer will take it. A new test makes the copy twelve times in a row; it passed in the one run it has had. rc2 has this fault |

Problems 6 to 12 came from a line-by-line review of the new code, not from failing tests.

## What only a person with an iPhone can check

Everything in `Physical_Device_Test_Checklist.md`. The most important: importing from Photos and Files, real camera footage (upright, HDR, 4K), smoothness of playback and scrubbing, heat and battery on a long export, the microphone, captions, and two-finger gestures.

## What you need to provide for an installable build

An Apple Developer Program membership and four values added to GitHub. The steps are in `Installation_Guide.md`. No source code needs changing. The signed build then goes to TestFlight, which is the simplest supported way to get it onto your phone without a Mac.

## What was not done from the stabilisation brief

- No memory, processor, battery or start-up measurement: these need a real phone or Apple's Instruments on a Mac.
- No simulator screen recordings; screenshots only.
- No tests of import from Photos or Files through the pickers.
- The outdated export calls (seven compiler warnings) are still in place.
- The 96 remarks from Apple's accessibility check are listed, not fixed.
