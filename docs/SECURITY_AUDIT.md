# Security audit

Done on 24 December 2026 by reading the whole repository and its git history against the parts of OWASP MASVS that apply to an app with no account and no network use. **Nothing was attacked or run; this is a code review, not a penetration test.** No dynamic analysis tool, jailbroken device or third-party scanner was used.

Result: no Critical or High findings. Four Medium, six Low, one Info.

## Findings

| ID | Severity | Finding | Where | Status |
|---|---|---|---|---|
| F1 | Medium | A duplicate that fails half-way (disk full) leaves a second folder holding the original's id; deleting either card then deletes the original | `Persistence/ProjectStore.swift` duplicate, refresh, delete | STATUS-F1 |
| F2 | Medium | A media file name read from the project file is joined to a folder path without checking, including for deletion; `../` would escape the project. Not reachable today (no project import), serious if import is added | `Domain/Project.swift`, `Editor/EditorViewModel.swift` pruneUnusedMedia | STATUS-F2 |
| F3 | Medium | The TestFlight workflow has no `permissions:` block and no environment gate round an Admin-role Apple key | `.github/workflows/testflight.yml`, `ci.yml` | STATUS-F3 |
| F4 | Medium | "Never leaves the device" was stated without mentioning that iPhone backups (iCloud or computer) include the app's projects; no explicit file protection | `ProjectStore.swift`, `docs/PRIVACY.md` | STATUS-F4 |
| F5 | Low | Very large numbers in a damaged project file could overflow and crash at launch, before the project is cleaned | `Domain/MediaTime.swift`, `Domain/Project.swift` | STATUS-F5 |
| F6 | Low | `.gitignore` did not cover `.p8` keys and other signing files | `.gitignore` | STATUS-F6 |
| F7 | Low | Actions pinned by tag, not commit; an input written straight into a shell line | workflows | STATUS-F7 |
| F8 | Low | Signed-build logs and file kept as artifacts of a public repository with default retention | `testflight.yml` | STATUS-F8 |
| F9 | Low | Temporary files are left if the app is killed mid-operation; nothing sweeps them at launch | several media files | STATUS-F9 |
| F10 | Low | A project that cannot be read stays on the phone with its media and cannot be removed | `ProjectStore.swift`, `Home/ProjectListView.swift` | STATUS-F10 |
| I1 | Info | `docs/prompt.docx` carries a personal name in its properties, and `docs/RELEASE_READINESS.md` states the Apple team id; the repository is public | docs | STATUS-I1 |

## Checked and found sound

- **Secrets.** No private keys, tokens, passwords or email addresses in the tracked files or in the history of either branch. The only author address is a GitHub no-reply address. The team id is not in the project file.
- **Folders kept out of git.** `NirvaishStudio_Release/`, its zip and `test-artifacts/` are ignored and untracked; they hold logs, screenshots, sample videos and an unsigned archive, no signing files.
- **Key handling in the signed build.** The key is written to a temporary folder with owner-only access, never printed, and deleted even when a step fails.
- **Network.** None: no `URLSession`, Network framework, web view, SDK or remote address. The only way anything leaves is the system share sheet. Captions require on-device recognition and list only languages that support it.
- **Permissions.** Microphone, speech recognition and add-to-Photos each have a purpose string and each is used. No camera or photo-library-read code exists and none is declared.
- **Privacy manifest.** UserDefaults (CA92.1) and disk space (E174.1) match the code. No file-timestamp or boot-time API is used.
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
