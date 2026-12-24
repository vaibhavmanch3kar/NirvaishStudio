# AI and automatic features: what they are and where they run

Checked against the code on 24 December 2026.

| Feature | What does the work | Where | Internet | Data sent anywhere |
|---|---|---|---|---|
| Captions from speech | Apple's Speech framework, with on-device recognition required (`requiresOnDeviceRecognition = true`); languages without on-device support are not offered | On the iPhone | No | None |
| Edit Doctor | The app's own arithmetic on brightness, edges and loudness | On the iPhone | No | None |
| Remove silences, duck music under voice | The app's own loudness measurement | On the iPhone | No | None |
| Green-screen keying, filters, colour | Core Image and Metal | On the iPhone | No | None |
| MultiPublish | Geometry only: the picture is centred and cropped or fitted. It does not recognise faces or subjects | On the iPhone | No | None |

## What the app does not have

- No generative AI, no cloud AI service and no third-party AI software.
- No model of the app's own is shipped; captions use the recogniser that is part of iOS.
- Nothing the user makes is used to train anything, because nothing leaves the phone.

## Wording to use and to avoid

- Captions may be described as "made on your iPhone". Do not promise accuracy; recognition quality depends on the language, the speaker and the recording, and has not been measured for Marathi or Hindi in this project.
- Edit Doctor should be described as "checks" or "looks for", not "AI" and not "guarantees". Its focus check is rough: on a small sample of real video it raised no false alarm and caught heavy blur, but it misses mild softness and has not been measured on iPhone camera footage (docs/KNOWN_ISSUES.md, item 17).
- MultiPublish should not be called "smart reframing" or "AI reframing": it does not find the subject.

## If a cloud or AI service is ever added

It must be off by default, explained before first use, started only by the user, listed here and in the privacy policy, and disclosed in the App Store privacy answers (guideline 5.1.2(i) requires disclosure and permission before personal data goes to third-party AI). The build check that forbids networking code would have to be changed deliberately, which makes the change visible in review.
