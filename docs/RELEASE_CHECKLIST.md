# App Store release checklist

What stands between this repository and a listing on the App Store. "Done" means it is in the repository and the build machine confirmed it; everything else needs you, a Mac, or an iPhone.

## 1. Things only you can do

| Step | Why | State |
|---|---|---|
| Join the Apple Developer Program (yearly fee, paid to Apple) | Without it nothing can be signed, put on an iPhone for more than a week, or submitted | Not done |
| Decide: enrol as an individual or as an organisation | An individual account shows your own legal name as the seller. Showing a business name needs an organisation account, which needs a D-U-N-S number | Your decision |
| Get access to a Mac with Xcode 16 or later (your own, borrowed, or a rented cloud Mac) | Signing, archiving, uploading and all the iPhone tests need one | Not done |
| Confirm the bundle identifier `com.nirvaish.studio` | It is permanent once the app is published | Your decision |
| Put the privacy policy on a public web page | App Store Connect requires a URL. The text is in `docs/PRIVACY.md` | Not done |
| Provide a support URL or email address shown on the listing | Required by App Store Connect | Not done |
| Check the name "Nirvaish Studio" is free on the App Store and does not clash with a trade mark | I have not checked either | Not done |

## 2. In the repository

| Item | State |
|---|---|
| Version 1.0.0, build 1 | Done |
| App icon, 1024 x 1024, no transparency | Done. Drawn by me as a starting point; replace it if you want a designed one |
| Permission wording: microphone, speech recognition, saving to Photos | Done |
| Privacy manifest (`PrivacyInfo.xcprivacy`): no tracking, no data collected, two declared system APIs | Done |
| Export-compliance key (the app has no encryption of its own) | Done |
| Release build for a real iPhone compiles | See `docs/STATUS.md` for the latest run |
| No test code in the Release build | See `docs/STATUS.md` |
| No third-party code, so no licences to ship | Done |
| No account, analytics, advertising or network use in the app | Done |
| Launch screen | Plain system launch screen. Acceptable; a branded one is optional |
| iPad | Not supported (iPhone only). Deliberate |
| Languages | English interface only |

## 3. Before submitting, on a Mac with your iPhone

1. Open the project in Xcode, choose your team under Signing & Capabilities, and run it on your iPhone.
2. Work through `docs/IPHONE_TEST_CHECKLIST.md`. Fix what it finds.
3. Take the App Store screenshots on the phone or in the simulator sizes App Store Connect asks for. The screenshots the tests produce use coloured test clips and are not suitable.
4. Product > Archive, then Distribute App > App Store Connect.
5. Install the uploaded build through TestFlight and repeat the short version of the checklist.

## 4. In App Store Connect

| Field | What to enter |
|---|---|
| Name, subtitle, description, keywords | Drafts in `docs/APP_STORE_LISTING.md` |
| Category | Photo & Video |
| Price | Your decision |
| Age rating | Answer the questionnaire; the app has no content of its own, no web access and no user-to-user features |
| App Privacy | "Data Not Collected". The reasoning is in `docs/PRIVACY.md` |
| Export compliance | No non-exempt encryption |
| Content rights | The app ships no third-party content |
| Review notes | Say that no login is needed, and that captions need a language the iPhone can recognise without a server |

## 5. Known risks at review

- **Never used by a person.** Until the checklist in section 3 is done, nobody has touched the app.
- **Captions may show "not available".** If the reviewer's phone has no on-device language, the caption screen says so and explains why. That is honest behaviour, but mention it in the review notes.
- **Minimum functionality is not a concern**, but screenshots must show the real app with real footage.
