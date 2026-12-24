# Privacy

## Privacy policy

The policy is `docs/legal/PRIVACY_POLICY.md`, and the same text is shown in the app under Settings, Privacy policy. Related documents in `docs/legal/`: terms of use, data retention and deletion, AI features disclosure, App Store privacy answers. All are drafts that a lawyer has not checked.

**iPhone backups.** The app's projects are included in the user's own iCloud or computer backup. Earlier wording said the videos "never leave the device" without this qualification; the policy and the Private Studio page now say it.

## App Store "App Privacy" answers

**Data Not Collected.** The app transmits nothing. Media, projects and settings never leave the device unless the user shares a finished file through the system share sheet.

## Why each permission exists

| Permission | Used for | Asked when |
|---|---|---|
| Microphone | Recording a voice-over | First tap on Voice |
| Speech recognition | Captions from the speech in a clip | First time captions are made |
| Add to Photos | Saving a finished video | First tap on Save to Photos |

Picking videos and photos uses the system picker, which needs no permission. The camera is not used.

## System APIs declared in the privacy manifest

| API | Reason code | What the app does with it |
|---|---|---|
| User defaults | CA92.1 | Remembers the chosen theme and the sort order of the project list |
| Disk space | E174.1 | Checks there is room before starting an export |
| Disk space | 85F4.1 | Edit Doctor shows the user how much room is free when an export would not fit |

## Checked in the code

- No networking code: no `URLSession`, no web views, no third-party SDKs. From 24 December 2026 every build on GitHub fails if any appears in the app's source.
- Captions set `requiresOnDeviceRecognition`, and languages without on-device support are not listed.
- Imported files are opened only through Apple's media frameworks and are refused if they cannot be read.
