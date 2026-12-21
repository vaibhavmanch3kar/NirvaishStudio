# Privacy

## Privacy policy (text for the public web page)

**Nirvaish Studio: privacy policy**

Nirvaish Studio is a video editor that works entirely on your iPhone.

- **No account.** You do not sign in, and the app does not ask who you are.
- **Nothing is collected.** The app has no analytics, no advertising and no tracking. It does not contact any server.
- **Your videos stay on your phone.** Videos, photos and sound you add are copied into the app's own storage on your iPhone so that your originals are never changed. They are not uploaded anywhere. Deleting a project deletes those copies; deleting the app deletes everything.
- **Microphone.** Used only while you record a voice-over, after you allow it. The recording is saved in your project on the phone.
- **Speech recognition.** If you ask for captions, the speech in your clip is turned into text by the iPhone itself. The app only offers languages the iPhone can recognise without a server, and requires that the sound is not sent anywhere.
- **Photos.** You choose what to add through the iPhone's own picker, so the app sees only what you pick. When you tap Save to Photos, the app asks for permission to add the finished video to your library; it cannot read your library with that permission.
- **Sharing.** If you share a finished video, it goes only where you send it.

If this changes in a later version, this page will say so before the change is released.

Contact: [your support email or web page]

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

## Checked in the code

- No networking code: no `URLSession`, no web views, no third-party SDKs.
- Captions set `requiresOnDeviceRecognition`, and languages without on-device support are not listed.
- Imported files are opened only through Apple's media frameworks and are refused if they cannot be read.
