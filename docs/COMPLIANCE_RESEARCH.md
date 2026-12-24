# Requirements research: App Store, privacy, India, EU

Read from official pages on 24 December 2026. "Page says" is what the official page states. "Reading" is an interpretation and **is not legal advice**. Passing these points does not make the app legally compliant; the legal questions at the end need a qualified person.

Not reached: meity.gov.in and pib.gov.in pages (refused); the DPDP Act was read from a Gazette copy hosted by PRS, and the DPDP Rules text was not read. No EU regulator guidance was read; the GDPR part rests on Articles 2 and 4 and Recital 18.

## 1. Submission

| Item | Page says | Source |
|---|---|---|
| Screenshots | 1 to 10 per size, JPEG or PNG, no transparency. At least one set for the medium iPhone display: 1179 × 2556 or 1206 × 2622 (portrait). Large display: 1260 × 2736, 1290 × 2796 or 1320 × 2868 | https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications |
| App preview video | Optional. Up to 3; 15 to 30 s; up to 500 MB; H.264 or ProRes; up to 30 fps; 886 × 1920 | https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications |
| Icon | 1024 × 1024, square, no rounded corners, opaque | https://developer.apple.com/design/human-interface-guidelines/app-icons |
| Text limits | Name 2–30; subtitle 30; promotional text 170; description 4,000; keywords 100 bytes; review notes 4,000 bytes | https://developer.apple.com/help/app-store-connect/reference/app-information |
| Required | Support URL, copyright, age rating, review contact (name, email, phone) | https://developer.apple.com/help/app-store-connect/reference/platform-version-information |
| Privacy policy URL | "A privacy policy URL is required for all apps." | https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy |
| Age rating | Tiers are 4+, 9+, 13+, 16+, 18+ | https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions |
| Encryption | `ITSAppUsesNonExemptEncryption` = NO when the app uses no encryption or only exempt forms | https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations |
| Toolchain | Since 28 April 2026 uploads must be built with Xcode 26 or later | https://developer.apple.com/news/upcoming-requirements/ |

Reading: upload one large-display set (1320 × 2868, which the build machine already produces from the iPhone 17 Pro Max simulator) and one medium-display set. The age rating answers are "none" throughout, giving 4+. The signed build already uses Xcode 26.3.

## 2. Privacy

- **"Data Not Collected".** Page says collecting means "transmitting data off the device in a way that allows you and/or your third-party partners to access it", and "Data that is processed only on device is not 'collected'". Reading: this app may select "No, we do not collect data from this app", as long as nothing reaches the developer. https://developer.apple.com/app-store/app-privacy-details/
- **Privacy manifest.** Keys: `NSPrivacyTracking`, `NSPrivacyTrackingDomains`, `NSPrivacyCollectedDataTypes`, `NSPrivacyAccessedAPITypes`. https://developer.apple.com/documentation/bundleresources/privacy-manifest-files
- **Reason codes** (Apple's wording, shortened):

| API | Code | Permits |
|---|---|---|
| UserDefaults | CA92.1 | Information only the app itself can reach |
| File timestamps | C617.1 | Timestamps, size or other metadata of files inside the app's own container |
| File timestamps | 3B52.1 | Files the user specifically granted access to, such as with a document picker |
| File timestamps | DDA9.1 | Showing timestamps to the user |
| Disk space | E174.1 | Checking there is room to write files, with behaviour the user can see |
| Disk space | 85F4.1 | Showing disk space to the user |
| System boot time | 35F9.1 | Measuring time between events inside the app |

- **Tracking permission.** Needed only to track or read the advertising identifier. Reading: not needed here. https://developer.apple.com/app-store/user-privacy-and-data-use/
- **Purpose strings.** Must be non-blank and "accurate, meaningful, and specific"; code that reaches a protected resource without one is rejected. https://developer.apple.com/documentation/uikit/requesting-access-to-protected-resources
- **Review guidelines** (page last updated 16 October 2026) https://developer.apple.com/app-store/review/guidelines/
  - 2.1: demo account only "if your app includes a login".
  - 2.3.3: screenshots "should show the app in use".
  - 2.5.14: a "clear visual and/or audible indication when recording".
  - 5.1.1(i): a privacy policy link in App Store Connect **and inside the app**, saying what is collected, "if any", and how data is kept and deleted.
  - 5.1.1(v): apps without significant account features must work without a login.
  - 5.1.2(i): sharing personal data with third-party AI must be disclosed and agreed to. Nothing was found requiring a label for on-device AI.

## 3. European Union: trader status

Page says every developer must declare a status in App Store Connect, "even if you don't distribute apps in the EU". A trader who is an individual must give an address or P.O. box, phone number and email, and these are shown on the product page in the EU. A non-trader shows no contact details, and EU users are told consumer-protection rights do not apply. Without a declaration the app is removed from the EU store. https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements

Reading: a free app with no advertising leans towards non-trader; publishing under a commercial brand, or planning to charge, leans towards trader. **This is the owner's decision.**

## 4. India: Digital Personal Data Protection Act 2023

- Status: the Rules were notified on 14 November 2025 with an eighteen-month phased start (government backgrounder: https://static.pib.gov.in/WriteReadData/specificdocs/documents/2025/nov/doc20251117695301.pdf). From search snippets only, the main duties start on 13 May 2027.
- Text: a Data Fiduciary is a person who "determines the purpose and means of processing of personal data" (s.2(i)). The Act does not apply to "personal data processed by an individual for any personal or domestic purpose" (s.3(c)(i)).
- Reading: the text does not address software that works only on the user's device. The stronger argument is that a developer who never receives or controls the data does no processing. The counter-argument is that the developer designs the purpose and means. People who use the app commercially may themselves owe duties to the people in their footage. **Needs an Indian privacy lawyer.**

## 5. GDPR

- Text: a controller "determines the purposes and means of the processing" (Art. 4(7)); the household exemption (Art. 2(2)(c)) is for users, and Recital 18 says the Regulation still applies to controllers or processors who provide the means. https://gdpr-info.eu/art-4-gdpr/ · https://gdpr-info.eu/recitals/no-18/
- Reading: a developer with no access to any data is generally argued to be neither controller nor processor; no regulator guidance was verified. **Needs a lawyer.**
- Still applies whatever the answer: support emails, TestFlight testers' details, and the logs of the website that hosts the privacy policy.

## Questions for a qualified person

1. Is the developer a Data Fiduciary (India) or a controller (EU) for an app that sends nothing off the device?
2. Trader or non-trader in the EU, given the brand and any plan to charge?
3. Are the Privacy Policy and Terms of Use drafts adequate for India and the EU?
4. Does a US year-end encryption self-classification report apply?
