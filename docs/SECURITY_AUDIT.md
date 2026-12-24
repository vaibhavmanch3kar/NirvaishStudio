# Security audit

Done on 24 December 2026 by reading the whole repository and its git history against the parts of OWASP MASVS that apply to an app with no account and no network use. **Nothing was attacked or run; this is a code review, not a penetration test.** No dynamic analysis tool, jailbroken device or third-party scanner was used.

Result: no Critical or High findings. Four Medium, six Low, one Info.

## Findings

| ID | Severity | Finding | Where | Status |
|---|---|---|---|---|
| F1 | Medium | A duplicate that fails half-way (disk full) leaves a second folder holding the original's id; deleting either card then deletes the original | `Persistence/ProjectStore.swift` duplicate, refresh, delete | **Fixed in code.** A project's id is now taken from its folder name when loaded, and a copy that fails removes its half-made folder. Tests: `testTheFolderDecidesWhichProjectAFileIs`, `testAVersionOfAProjectThatIsNotThereLeavesNothingBehind`. Remaining risk: none known |
| F2 | Medium | A media file name read from the project file is joined to a folder path without checking, including for deletion; `../` would escape the project. Not reachable today (no project import), serious if import is added | `Domain/Project.swift`, `Editor/EditorViewModel.swift` pruneUnusedMedia | **Fixed in code.** A file name must be a plain name (no slash, backslash, leading dot or null, at most 255 characters) or the project is refused; deletion checks again. Tests: `testOnlyPlainFileNamesAreAccepted`, `testAProjectFileThatPointsOutsideItsFolderIsRefused`. Remaining risk: low |
| F3 | Medium | The TestFlight workflow has no `permissions:` block and no environment gate round an Admin-role Apple key | `.github/workflows/testflight.yml`, `ci.yml` | **Partly fixed.** Both workflows now have `permissions: contents: read`, and the key is given only to the two steps that need it. **Owner's action still open:** put the three secrets in a GitHub Environment with a required reviewer, and try an App Manager key again in place of the Admin one. Remaining risk: medium until then, because anyone who can push to the repository can run the upload |
| F4 | Medium | "Never leaves the device" was stated without mentioning that iPhone backups (iCloud or computer) include the app's projects; no explicit file protection | `ProjectStore.swift`, `docs/PRIVACY.md` | **Accepted, and now stated.** Private Studio and the privacy policy say that an iPhone backup includes the projects. Files keep iOS's default protection (unreadable until the phone is first unlocked after a restart); stricter protection was not set because exports continue in the background with the phone locked. Remaining risk: low; a person with the user's backup and its password can read the projects |
| F5 | Low | Very large numbers in a damaged project file could overflow and crash at launch, before the project is cleaned | `Domain/MediaTime.swift`, `Domain/Project.swift` | **Fixed in code.** Time arithmetic stops at the limit in place of trapping. Test: `testTimeArithmeticStopsAtTheLimitInsteadOfTrapping`. Remaining risk: low; a frame rate far outside the normal range in a hand-edited file is clamped where it is used, not where it is read |
| F6 | Low | `.gitignore` did not cover `.p8` keys and other signing files | `.gitignore` | **Fixed.** Keys, certificates, `.env` files, export options, archives and app files are ignored. No such file was ever committed (history checked) |
| F7 | Low | Actions pinned by tag, not commit; an input written straight into a shell line | workflows | **Fixed.** Both actions are pinned to a commit; the input goes through an environment variable |
| F8 | Low | Signed-build logs and file kept as artifacts of a public repository with default retention | `testflight.yml` | **Fixed.** Kept three days in place of ninety. The logs were read for secrets and none were found; the bundle id and team id do appear, and they are not secret |
| F9 | Low | Temporary files are left if the app is killed mid-operation; nothing sweeps them at launch | several media files | **Mostly fixed.** Working files left in the temporary folder are removed when the app starts (test: `testOnlyTheAppsWorkingFilesAreSweptAway`), and a photo-to-video write that fails is now cancelled. Not done: asking iOS for extra time when a voice recording is being copied in as the app goes to the background. Remaining risk: low |
| F10 | Low | A project that cannot be read stays on the phone with its media and cannot be removed | `ProjectStore.swift`, `Home/ProjectListView.swift` | **Fixed in code.** Settings shows how many projects cannot be read and removes them after asking. Test: within `testAProjectFileThatPointsOutsideItsFolderIsRefused` |
| I1 | Info | `docs/prompt.docx` carries a personal name in its properties, and `docs/RELEASE_READINESS.md` states the Apple team id; the repository is public | docs | **Open, owner's decision.** Not secret, but personal. Removing them from the current files is simple; removing them from the repository's history means rewriting history, which should only be done on the owner's say-so |

## Checked and found sound

- **Secrets.** No private keys, tokens, passwords or email addresses in the tracked files or in the history of either branch. The only author address is a GitHub no-reply address. The team id is not in the project file.
- **Folders kept out of git.** `NirvaishStudio_Release/`, its zip and `test-artifacts/` are ignored and untracked; they hold logs, screenshots, sample videos and an unsigned archive, no signing files.
- **Key handling in the signed build.** The key is written to a temporary folder with owner-only access, never printed, and deleted even when a step fails.
- **Network.** None: no `URLSession`, Network framework, web view, SDK or remote address. The only way anything leaves is the system share sheet. Captions require on-device recognition and list only languages that support it.
- **Permissions.** Microphone, speech recognition and add-to-Photos each have a purpose string and each is used. No camera or photo-library-read code exists and none is declared.
- **Privacy manifest.** UserDefaults (CA92.1) and disk space (E174.1, and 85F4.1 added with Edit Doctor) match the code. No file-timestamp or boot-time API is used.
- **Logging.** One `NSLog`, inside the debug-only test support file.
- **Test hook.** The whole file and each call to it are inside `#if DEBUG`; the build log check finds no mention of it in the Release build.
- **Saving.** Atomic writes, a save after every edit and when the app leaves the foreground; a file that fails to decode is never overwritten; newer formats are refused.
- **Media.** Empty or unreadable imports are refused and their copy removed. No `try!`, `fatalError` or risky force unwrap.

## Not determined

- Repository settings on GitHub (default token permissions, secret scanning).
- Behaviour when a copy runs out of space half-way, and with a symbolic link chosen in Files.
- Anything that needs the app running under a debugger or on a modified phone.

## Remaining risk

See the Status column. Anything marked "open" or "owner" is still to do.
