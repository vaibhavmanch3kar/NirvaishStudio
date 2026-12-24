# App Store Connect: privacy and compliance answers

Prepared on 24 December 2026 from the code as it is on the `release-hardening` branch. Each answer says what it rests on. The owner enters these; nothing here has been submitted.

## App Privacy

| Question | Answer | Rests on |
|---|---|---|
| Do you or your third-party partners collect data from this app? | **No, we do not collect data from this app** | No networking code (checked on every build), no SDKs, no account. Apple's definition: data processed only on the device is not collected |
| Tracking | Not applicable | No advertising identifier, no tracking permission requested |
| Privacy policy URL | https://vaibhavmanchekar.com/nirvaish-studio/privacy | Live since 24 December 2026 |

If analytics, crash reporting other than Apple's, a feedback form, sign-in or any cloud feature is ever added, these answers must be redone before that version is submitted.

## Privacy manifest (`PrivacyInfo.xcprivacy`)

| Key | Value |
|---|---|
| NSPrivacyTracking | false |
| NSPrivacyTrackingDomains | empty |
| NSPrivacyCollectedDataTypes | empty |
| UserDefaults | CA92.1 (the theme choice, read only by the app) |
| Disk space | E174.1 (refusing an export when space is short) and 85F4.1 (Edit Doctor shows the free space it found) |

No file-timestamp or system-boot-time API is used.

## Permission texts

| Permission | When asked | Used for |
|---|---|---|
| Microphone | First tap on Record | Voice-over |
| Speech recognition | First use of captions | Captions, on the device |
| Add to Photos | First "Save to Photos" | Saving a finished video |

Not requested: camera, photo library reading (the system picker is used), location, contacts, tracking.

## Other questions

| Question | Answer | Note |
|---|---|---|
| Export compliance: does the app use encryption? | `ITSAppUsesNonExemptEncryption` = NO is set | The app calls no encryption and has no networking. Whether a US year-end self-classification report applies is a question for a qualified person |
| Age rating questionnaire | "None" to every content and capability question | No web access, no user content shared in the app, no messaging, no advertising. Entered in App Store Connect on 24 December 2026; Apple's result is 4+. "Social Media Disabled for Users Under 13" is answered No because the app has no social media at all; "Parental Controls" and "Age Assurance" are No because the app has neither |
| Sign-in / demo account for review | None needed | The app has no login |
| Content rights | The app ships no third-party content. Answered "No" in App Store Connect on 24 December 2026 | See `THIRD_PARTY_NOTICES.md` |
| EU Digital Services Act trader status | **Non-trader**, declared by the owner on 24 December 2026 | See `docs/COMPLIANCE_RESEARCH.md` section 3. A trader's address, phone and email are shown publicly in the EU |
| Made for Kids | No | General audience |
| China mainland: Security Assessment | No, answered 24 December 2026 | No messaging; no distribution of AI-generated content |
| China mainland: AI Generated or Synthetic Content | No, answered 24 December 2026 | No generative AI. Captions are speech-to-text by the iOS recogniser; not checked with a lawyer |

## Review notes to paste

> Nirvaish Studio is an offline video editor. It has no account and no network use, so no demo login is needed. To try it: tap "New project", choose a shape, add a video from Photos, then trim, add a title and export. The microphone is asked for only when recording a voice-over, speech recognition only when making captions (recognised on the device), and Photos only when saving a finished video.
