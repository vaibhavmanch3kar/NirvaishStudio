# Nirvaish Studio on your iPhone: install, test, update

Written 22 December 2026 for a Windows PC with no Mac.

## Read this first

- **No installable build exists today.** An iPhone runs only apps that Apple has signed for a known developer. This project has no Apple Developer account yet, so nothing in the repository or in the `rc2-ios` release can be installed. The "unsigned archive" there only proves the app compiles for a real iPhone.
- **The app has never run on a real iPhone.** Everything so far was tested in iPhone simulators on a Mac rented from GitHub. Your phone will be the first.
- **The signing workflow has never run to the end.** It is written, but it needs your account to run. Expect one or two rounds of fixes on its first run.
- Facts about Apple's prices, limits and screens below are from my memory of Apple's rules and are marked "check". Apple changes them; the page you see wins.

## 1. What you need

| Item | Detail |
|---|---|
| iPhone | iOS 18.0 or later. About 1 GB free for testing; more for 4K exports. |
| Apple ID | With two-factor authentication switched on. |
| Apple Developer Program membership | Paid, yearly. 99 US dollars a year as far as I know (check at developer.apple.com). Enrol as an individual. |
| TestFlight app | Free, from the App Store, on the iPhone. |
| GitHub account | The one that owns the private repository `NirvaishStudio`. Already in place. |
| Windows PC | Only a web browser. No software to install, no cable. |
| Files from the project | None to download. The build is made and signed on GitHub's Mac and sent straight to Apple. |

You do **not** need: a Mac, Xcode, iTunes, a USB cable, your iPhone's identifier (UDID), or any third-party "sideloading" tool.

## 2. Installation methods compared

| Method | Needs | From Windows | Verdict |
|---|---|---|---|
| **TestFlight** | Developer Program membership | Yes, browser only | **Recommended: simplest and safest.** Apple's own route. No device registration. Updates arrive in the TestFlight app. |
| Ad hoc file (.ipa) | Membership, plus your iPhone's UDID registered with Apple | The file can be made on GitHub, but I know of no Apple-supported way to put it on the phone from Windows | More work for the same result. Not recommended. |
| Xcode with a cable | A Mac. A free Apple ID works but the app stops opening after 7 days | No | Not possible here. |
| Free Apple ID, no Mac | Third-party tools that ask for your Apple ID password | | **Do not use.** Not Apple's, and they handle your password. |

## 3. How signing works here

You never handle a certificate yourself.

1. You create an **API key** in App Store Connect. It lets a build machine act for your developer account.
2. You store the key and three ids as **secrets** in the GitHub repository. GitHub encrypts them; they are not shown again, not even to you, and I never see them.
3. When the workflow "Signed build for TestFlight" runs, GitHub's Mac asks Apple for a signing certificate and a provisioning profile (Xcode's "automatic signing"), builds the app, signs it and uploads it to TestFlight. The key file is deleted from the machine at the end of the run.

**Never paste the key, a password or a verification code into this chat.** They go into Apple's and GitHub's own pages only.

## 4. Step by step (TestFlight)

Steps 1 to 6 need your Apple ID, your payment and your agreement to Apple's terms, so only you can do them.

### Step 1. Join the Apple Developer Program
On the iPhone, install Apple's **Apple Developer** app, sign in, open Account and choose **Enroll**. Pick Individual. Pay. Approval takes from minutes to a couple of days (check).

### Step 2. Register the app's identifier
In a browser: developer.apple.com → Account → Certificates, IDs & Profiles → Identifiers → **+** → App IDs → App. Description: `Nirvaish Studio`. Bundle ID, Explicit: `com.nirvaish.studio`. No capabilities need ticking. Register.

If Apple says the identifier is taken, choose another (for example `com.nirvaish.studio.app`) and tell me; I will change it in the project before the first build. **Choose it once: changing it later makes a different app, and projects do not move across.**

### Step 3. Create the app's record
appstoreconnect.apple.com → Apps → **+** → New App. Platform iOS. Name `Nirvaish Studio` (any free name). Language English. Bundle ID: the one from step 2. SKU: `nirvaishstudio`. Full access.

### Step 4. Create the API key
App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys → **+**. Name `GitHub build`. Access: **Admin** (automatic signing needs it, as far as I know; if App Manager works we can lower it later). Then:

- Download the `.p8` file. **It can be downloaded only once.** Keep it somewhere private.
- Note the **Key ID** (in the list) and the **Issuer ID** (above the list).
- Your **Team ID** (ten characters) is at developer.apple.com → Account → Membership details.

### Step 5. Put the four values into GitHub
github.com → the `NirvaishStudio` repository → Settings → Secrets and variables → Actions → **New repository secret**. Create four, with exactly these names:

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | the Team ID |
| `APP_STORE_CONNECT_KEY_ID` | the Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | the Issuer ID |
| `APP_STORE_CONNECT_KEY` | the whole text of the `.p8` file: open it in Notepad, select all, copy, paste. Include the BEGIN and END lines. |

### Step 6. Make yourself a tester
App Store Connect → your app → TestFlight → Internal Testing → **+** → create a group (for example `Me`) and add your own account. Internal testers need no review by Apple (check).

### Step 7. Start the build
github.com → the repository → Actions → **Signed build for TestFlight** → Run workflow → branch `main`, "Send the build to TestFlight" ticked → Run. Or tell me the secrets are in place and I will start it and read its log.

It takes roughly 10 to 20 minutes (a guess; it has never run). Afterwards Apple processes the upload for a few minutes to an hour and emails you. If Apple rejects it, the reason is in that email; send me the reason, not the key.

### Step 8. Install
On the iPhone: install **TestFlight** from the App Store, sign in with the same Apple ID, and Nirvaish Studio appears there. Tap Install. A TestFlight build can be opened for 90 days after upload (check); a newer build restarts the clock.

### Step 9. First opening
The app asks for permissions only when you first use the feature:

- **Microphone**: when you tap Voice to record a voice-over.
- **Speech recognition**: when you make captions.
- **Photos (add only)**: when you tap Save to Photos after an export.

Choosing videos from Photos shows Apple's own picker and needs no permission. The app needs no account, no sign-in and no internet connection.

## 5. Testing checklist

Write the result beside each line. Note the iPhone model and iOS version at the top. Take a screenshot or screen recording of anything wrong and tell me what you did just before.

iPhone model: ________  iOS version: ________  Build number (TestFlight shows it): ________

### A. Install and first run
- [ ] Installs from TestFlight and opens to the empty project list.
- [ ] Close and reopen: opens within a couple of seconds.
- [ ] Settings screen opens; version shown matches TestFlight.

### B. Projects
- [ ] Create one project in each shape: 9:16, 16:9, 1:1, 4:5, 3:4, 4:3, 21:9. The preview has that shape.
- [ ] Rename, duplicate and delete a project from the list.
- [ ] Force-quit in the middle of editing, reopen: the project is as it was after the last edit.

### C. Bringing media in
- [ ] Three videos from Photos filmed on this phone: one upright, one sideways, one with the front camera. All the right way up.
- [ ] A video from Files.
- [ ] A 4K video, a slow-motion video, an HDR video, a screen recording.
- [ ] A photo, and music from Files (mp3 and m4a).
- [ ] A long video (10 minutes or more): how long before it appears? ______ s

### D. The workspace
- [ ] Upright: preview, tools and timeline all reachable with one thumb.
- [ ] On its side: side strip, preview, tools panel and full-width timeline all visible; nothing under the notch or the home bar.
- [ ] Hide the tools panel; show the preview on the whole screen; come back.
- [ ] Turn the phone while a video is playing: it keeps playing, nothing jumps.
- [ ] Are the teal-on-dark colours readable outdoors and at low brightness?

### E. Timeline editing
- [ ] Scrub: the picture follows the finger without stutter.
- [ ] Pinch the timeline to zoom in and out.
- [ ] Drag each clip edge to trim. Easy to grab? Accurate?
- [ ] Split, delete, duplicate, move earlier and later. Undo and redo each.
- [ ] Scissors menu: remove what comes before the playhead; undo; remove what comes after; undo.
- [ ] Hold the frame at the playhead: the still is exactly the frame you saw.

### F. Clip tools
- [ ] Speed: slower and faster; the voice keeps its pitch.
- [ ] Speed points: "Slow in the middle" on a clip with speech. Smooth?
- [ ] Play a 20-second clip with speech backwards. Time taken: ______ s. Picture smooth, sound backwards, in step?
- [ ] Leave the editor while a backwards copy is being made, come back: nothing broken.
- [ ] Fill, zoom, turn, mirror; each filter; each colour slider.
- [ ] Pan/Zoom: pinch and drag the picture, unlink, set the End, Apply; play it; split the clip and change one half.
- [ ] A transition between two clips: tap the + on the join, pick one, change its length; it plays in the preview and in the export.
- [ ] The time ruler follows the zoom; sound clips show loudness bars.
- [ ] Dragging the end of a title or sound clip near the playhead or a join: it catches, with a line and a tap.
- [ ] Green screen on a clip filmed against a green cloth. How clean is the edge?

### G. Layers
- [ ] A video on top: move, pinch and turn it on the preview. In step with the main video while playing?
- [ ] A photo on top; put it behind the video.
- [ ] Keyframes: set two, play, the layer glides.

### H. Titles
- [ ] A Marathi title with joined letters and matras (for example क्षत्रिय, श्री, कृष्ण). Shaped correctly?
- [ ] Each typeface: Standard, Rounded, Serif, Typewriter. (Marathi keeps the system's Devanagari letters in all four; that is expected.)
- [ ] Bold, slanted, outline at half and full, letter spacing, line spacing.
- [ ] Two lines of text: left, centre, right.
- [ ] Dark box and shadow on and off; each colour.
- [ ] Drag and pinch the title on the preview.
- [ ] The title looks the same in the exported file as in the preview.

### I. Sound
- [ ] Music: volume, mute, fade in, fade out.
- [ ] Voice-over: the permission question appears once; recording starts; Stop puts it on the timeline in the right place.
- [ ] Voice-over with wired and with Bluetooth earphones.
- [ ] A call or alarm during a recording: the recording ends cleanly and is kept.
- [ ] Refuse the microphone, tap Voice again: the message says where to allow it.
- [ ] "Lower under voice": the music dips while the voice plays.
- [ ] Separate the sound from a clip. Cut out silences.
- [ ] Captions: which languages are offered? Try Marathi, Hindi and English. Wrong words in a 30-second clip: ______. (Captions have never been run at all; a simulator cannot.)

### J. Export
- [ ] 1080p, one-minute video. Time: ______ s
- [ ] 4K, one-minute video. Time: ______ s (or the message shown)
- [ ] 60 fps export of 60 fps footage.
- [ ] The file plays in Photos and looks and sounds like the preview.
- [ ] Sound and picture in step at the end of a five-minute video.
- [ ] Cancel half-way; start another.
- [ ] Leave the app during an export and return. Lock the phone during an export.
- [ ] Share to WhatsApp and to Files.
- [ ] Refuse Photos, tap Save to Photos again: the message says what to do.

### K. Stress and battery
- [ ] Ten-minute project, twenty clips: still responsive?
- [ ] Export it. Phone hot? Battery used: ______ %
- [ ] Phone nearly full, start an export: refuses with a clear message.
- [ ] Twenty minutes of use without a crash.

### L. Accessibility
- [ ] VoiceOver: every button says what it is.
- [ ] Largest text size: nothing important cut off.
- [ ] Reduce Motion and Increase Contrast on: still usable.

### Sending me the results
TestFlight has its own feedback: take a screenshot in the app and choose Share Beta Feedback, or it offers to send a report after a crash (check). Otherwise type the results here. Do not send videos that contain private material; describe them instead.

## 6. Troubleshooting

| What you see | Likely cause | What to do |
|---|---|---|
| Workflow stops at "Check that the Apple details have been provided" | A secret is missing or misnamed | Compare the four names in step 5, letter for letter. |
| "Authentication failed", "invalid key" or 401 in the archive step | Key text pasted incompletely, or Key ID / Issuer ID swapped | Re-create `APP_STORE_CONNECT_KEY` with the whole file including the BEGIN and END lines. A key that was revoked needs a new one. |
| "No profiles for 'com.nirvaish.studio' were found" or "bundle identifier is not available" | The identifier in step 2 is missing, or differs from the project's | Check step 2. If you had to choose a different identifier, tell me. |
| "No account for team" or a team error | Wrong Team ID, or membership not active yet | Check the ten characters; wait for Apple's enrolment email. |
| "A required agreement is missing or has expired" | Apple has new terms to accept | Sign in at developer.apple.com and App Store Connect and accept them. |
| "Cloud signing permission error" | The API key's role is too low | Create the key with the Admin role. |
| Upload succeeds, then Apple's email says the build is invalid | Something only Apple's check sees (icon, a declaration, build tool age) | Send me the text of the email. |
| "The bundle version must be higher than the previously uploaded version" | Same build number sent twice | Run the workflow again; each run uses a new number. |
| Build never appears in TestFlight | Still processing, or rejected by email | Wait up to an hour; check the email of the account holder. |
| TestFlight on the phone shows no app | Different Apple ID on the phone, or you are not in the tester group | Step 6; sign in to TestFlight with the same Apple ID. |
| "Missing Compliance" beside the build | Apple's encryption question | Should not appear (the app already declares it uses no special encryption). If it does, answer "None of the algorithms mentioned above". |
| App opens then closes at once | A real fault | Tell me the iPhone model and iOS version; send the crash report through TestFlight. |
| "This beta has expired" | 90 days passed | Run the workflow again and update in TestFlight. Do not delete the app. |
| The run sits "queued" for many minutes | GitHub has no Mac free | Not a fault. Wait, or cancel and re-run. |

## 7. Updating without losing your projects

**Where your work lives.** Projects are stored inside the app's private storage on the iPhone (Application Support → Projects). Videos, photos and sound you add are **copied into the project**, so deleting the original from Photos does not break it. Nothing is stored online.

**The safe way to update**

1. I change the app and the tests pass.
2. The workflow "Signed build for TestFlight" runs again. The build number rises by itself.
3. On the iPhone, open TestFlight and tap **Update** (or switch on automatic updates there).

Installing over the top keeps every project. This holds as long as the identifier `com.nirvaish.studio` and your developer team stay the same.

**What does lose your projects**

- **Deleting the app.** iOS removes its storage with it. Never delete it to "fix" something; update instead.
- **Changing the bundle identifier or moving to another developer account.** iOS treats that as a different app.
- "Offload App" in iPhone Storage keeps the data (check), but I would not rely on it for work that matters.

**Limits you should know**

- **The app cannot yet export or back up a project as a file.** The only copies outside the app are your finished exported videos, and whatever your iPhone backup (iCloud or a computer) holds. A backup includes app storage as far as I know, but I have not tested restoring this app from one. Until a project export exists, **export any video you care about before updating**, and keep the original footage.
- **Going back to an older build is one-way risky.** A newer build may upgrade the project format; an older build then refuses to open those projects rather than damage them. Do not install an older build over a newer one.
- **Test builds are test builds.** Do not keep your only copy of important work in a build that has never been on a phone before.

## 8. After testing

Send me the filled checklist. I fix what failed, the tests run, and a new build goes to TestFlight the same way. Only after you have confirmed features on your iPhone do they move from "Tested" to "Verified" in `FEATURE_MATRIX.md`.
