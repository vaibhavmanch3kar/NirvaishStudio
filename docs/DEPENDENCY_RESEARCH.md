# Dependencies: what needs money, a licence, a server or an outside service

Last updated 22 December 2026.

## Today

No dependency has been added. The app uses only frameworks that ship with iOS, and makes no network connection.

The open-source projects named in the original brief were not evaluated, and the licences listed there were not verified. GPL code is to be avoided unless approved, so none should be adopted without checking its licence at the source first. The WSM tool was assessed and rejected: `docs/WSM_COMPATIBILITY.md`.

## Features in the product vision that cannot be built from Apple's frameworks alone

None of these will be started until the owner has chosen an option. **No price below has been checked against a current price list unless it says so**; where it says "not priced", a quote is needed before deciding.

| Feature | Why it needs something extra | Options |
|---|---|---|
| Publishing on the App Store | Apple Developer Program membership. Apple lists it at 99 US dollars a year (the figure in India is set by Apple in rupees; check the enrolment page). A Mac, or a rented cloud Mac, is also needed to sign and upload. | No alternative for the App Store. |
| Publishing on Google Play (Android phase) | Google charges a one-time registration fee, listed at 25 US dollars. | No alternative for Google Play. |
| Music, sound effects, stock images, stock video | The app may only ship items whose licence allows redistribution inside an app. Most "royalty-free" libraries allow use in a finished video but not redistribution as a library. | (a) Commission or record original items: owned outright; cost per item, not priced. (b) Public-domain or CC0 items, each licence checked and recorded. (c) A commercial library with an app-redistribution licence: not priced. (d) Ship none and let users bring their own, as now. |
| Fonts | Font licences usually forbid embedding in an app for users to render with. | Fonts under the SIL Open Font License can be bundled, including Devanagari fonts for Marathi and Hindi. Each licence to be recorded in `THIRD_PARTY_NOTICES.md`. |
| Asset store and a catalogue of thousands of templates | Needs file hosting, a catalogue service, and people to make the items. If items are sold, Apple requires in-app purchase and takes a commission. | (a) Bundle a small built-in set: no server. (b) Host downloadable packs as plain files on a storage service: low running cost, not priced. (c) A full store with accounts and purchases: a backend project of its own. |
| "Trending" templates | Needs usage figures from users, which conflicts with the no-tracking rule unless users opt in. | Curate a "featured" list by hand instead. |
| AI object removal (Magic Remover) | iOS has no framework that removes an object from video and fills the gap. | (a) Run an open model on the phone: licence must be checked, large download, slow on older phones. (b) A paid cloud service: per-use cost, and the user's video leaves the phone, so explicit consent each time. (c) Leave it out. |
| AI style effects, AI video enhancement | Same position: need a model. | Same three options. |
| Translating captions into another language | Apple has an on-device Translation framework; which Indian languages it covers is unchecked. | (a) Apple's framework where it covers the language: free. (b) A paid cloud translation service, with consent. |
| Studio-quality text-to-speech | Apple's built-in voices are free but plain, and Marathi coverage is unchecked. | (a) Built-in voices. (b) A paid voice service, with consent and per-use cost. |
| Help desk, community forum, feature requests | Need a hosted service and someone to answer. | (a) A support email address and an in-app FAQ: no service needed. (b) A hosted help desk or forum product: subscription, not priced. |
| Direct posting to YouTube, Instagram, TikTok | Each needs a developer registration with that company, their review, and sign-in inside the app. | The system share sheet, already built, hands the finished video to whichever of those apps is installed. |
| Android and desktop apps | Separate codebases. The iOS code cannot be reused; only the project format and the design carry over. | Decide after the iPhone app is stable. |

## Features that need no outside dependency

Everything else in the vision can be built on the phone with Apple's own frameworks at no licence cost: a second video layer, reverse, freeze frame, speed ramping, masks, blending modes, LUT files, handwriting, camera capture, waveforms, EQ and audio filters, volume envelopes, background removal for people, motion tracking, scene detection, smart reframing, automatic colour correction, blur detection, project backup, onboarding and an offline help section. The cost is development and testing time, and each one still needs checking on a real iPhone.
