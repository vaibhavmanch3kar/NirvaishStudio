# Innovation report: the ten proposed features

24 December 2026. The scores are a judgement made for this report, not measurements. The competitor column comes from `docs/COMPETITOR_RESEARCH.md`, which rests on public pages and was not checked inside the other apps.

**None of these is shown to be a world first, and nothing here supports saying so.**

## Scores

1 is poor and 10 is good in every column. "Ease" is high when the work is small.

| | Proposal | User benefit | Differs from others | Advertising value | Feasible now | Reliable | Privacy | Ease | Total / 70 |
|---|---|---|---|---|---|---|---|---|---|
| A | Smart Editing Doctor | 9 | 8 | 9 | 8 | 7 | 10 | 6 | **57** |
| I | Export Confidence Check | 8 | 7 | 6 | 9 | 9 | 10 | 8 | **57** |
| E | Private Offline Creator Mode | 7 | 6 | 8 | 10 | 10 | 10 | 9 | **60** |
| B | One Project, Multiple Platforms | 9 | 5 | 9 | 8 | 7 | 10 | 6 | **54** |
| J | Smart Project Rescue | 7 | 6 | 5 | 7 | 7 | 10 | 6 | 48 |
| F | Project Time Machine | 8 | 6 | 7 | 6 | 6 | 10 | 4 | 47 |
| C | Brand Memory | 7 | 4 | 6 | 7 | 8 | 10 | 5 | 47 |
| H | Small Business Reel Express | 8 | 5 | 8 | 5 | 6 | 10 | 3 | 45 |
| G | Beginner Assist | 6 | 3 | 4 | 6 | 7 | 10 | 5 | 41 |
| D | Regional Creator Studio | 8 | 6 | 8 | 3 | 4 | 9 | 2 | 40 |

## The three for the first release

The owner's choice was Edit Doctor, MultiPublish and Private Studio. The scores agree, with Export Confidence Check folded into Edit Doctor, where it belongs: one place that answers "is this ready to export, and did the export come out right?".

### Edit Doctor (A, with I) — built

- **What it does.** Before export it looks for: missing files; too little free storage; titles whose middle is outside the safe area; pictures that leave bars; black clips; dark clips; a clip that may be out of focus; no audible sound; sound that is cut off, silent, paused for a long time, or much quieter in one clip than another. Three fixes are offered, each a single undoable edit: move a title inside, fill the frame, brighten. "Show me" selects the item and moves the playhead to it. After an export the app compares the file's size, length, frame rate and sound with what was asked for and says so.
- **What it does not do.** It does not judge colour, composition, music loudness against speech, spelling, or anything about meaning. It looks at three frames of each clip and at most two minutes of its sound, and at the first 24 clips only. The focus check is rough and its limits were set by arithmetic, not by trying real footage.
- **Others.** A check of the user's own timeline before export was not found in any of the eight competitors; neither was a comparison of the finished file with the settings. Confidence is moderate for the first and low for the second, because export screens are rarely documented.
- **What may be said.** "Checks your project before you export." "Finds titles that platforms would cover." Not "only", "first" or "AI".

### MultiPublish (B) — built

- **What it does.** From the home screen, makes separate projects for YouTube, Shorts, Reels, WhatsApp Status, square and portrait posts. Each has the new shape and safe area, pictures set to fill or to show whole, titles moved inside the safe area and made smaller when the frame narrows. The original is only read. Each version is edited and exported on its own.
- **What it does not do.** It does not find the subject of the picture: a fill is a centred crop until the user moves it with Pan/Zoom. It does not export all versions in one step. Each version copies the videos, so storage use multiplies. A later change to the original does not reach the versions.
- **Others.** Automatic reframing is common (CapCut Pro, Adobe Premiere, Final Cut Pro for iPad, DaVinci Resolve Studio), and some of it follows the subject, which this does not. Making several editable versions in one step was not found.
- **What may be said.** "One project, a version for every platform." Not "smart reframe" or "AI".

### Private Studio (E) — built

- **What it does.** A page that states where the user's work is, lists the two ways a video leaves the app, shows iOS's current answer for each permission with a way to change it, and shows the room used. The privacy policy is readable in the app. A check on every build stops it if networking code appears.
- **What it does not do.** It is not a mode to switch on: the whole app already works this way. It does not encrypt projects beyond what iOS does for every app, and it does not keep projects out of the user's own iPhone backup.
- **Others.** KineMaster and VN make per-feature statements about on-device working; DaVinci Resolve declares no data collection. A named page of this kind was not found.
- **What may be said.** "Works without the internet." "No account. No uploads." Not "completely secure" or "the most private".

## The other seven

| | Proposal | Standing | Why not now |
|---|---|---|---|
| J | Smart Project Rescue | Partly there | Saves are atomic and happen after every edit; a damaged project is never overwritten; a repaired project keeps a backup of its file; unreadable projects can be removed. Relinking a missing file, and recovery after a crash mid-export, are not built |
| F | Project Time Machine | Planned | Named restore points are feasible (the project is one JSON file), but need a storage limit, a browsing screen and migration tests. Second release |
| C | Brand Memory | Planned | Saving a logo, colours and a title style and applying them to a new project is a contained piece of work. One competitor offers a brand kit on a team plan. Second release |
| I | Export Confidence Check | Built into Edit Doctor | – |
| H | Small Business Reel Express | Planned | A guided "photos in, reel out" flow needs original templates and music the project has the rights to. None exist yet |
| G | Beginner Assist | Planned | Hints on first use. Low differentiation; do after real users show where they get stuck |
| D | Regional Creator Studio | Planned, needs decisions | Marathi and Hindi interface text needs a native review; decorative Devanagari fonts need licences; caption accuracy in Marathi and Hindi is unmeasured. The interface is English only today, though titles in Devanagari render with the iPhone's fonts |

## What would change these conclusions

- Checking each competitor's export screen by hand, which would raise or remove the "not found" entries.
- Running Edit Doctor on real footage from several phones, which would show how often the dark and focus checks are wrong.
