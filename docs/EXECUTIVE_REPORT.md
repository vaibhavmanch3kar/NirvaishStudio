# Nirvaish Studio 1.0.0: production readiness report

24 December 2026. Commit 5ea5c09 on `main`. Everything below was done on this date unless it says otherwise.

## Recommendation

**Submitted for review by the owner on 25 December 2026 (version 1.0, build 9; status "Waiting for Review"; manual release).** The recommendation in this report was not to submit until the blockers below were cleared; the owner decided to submit with the lawyer review, the editor screenshot showing a child, and the Admin upload key still open. They remain open and should be settled before the release button is pressed. Later the same day the owner had the version withdrawn from review to change the pictures: the screenshot showing a child was replaced and a MultiPublish screenshot added (ten of ten), so that item is cleared. The owner resubmitted it the same day; the status read "Waiting for Review" again. Apple then asked for information under Guideline 2.1 (a screen recording from a physical iPhone and written answers), naming no fault in the app; the owner replied with both the same day, and the item waits for the owner to click Resubmit to App Review.

**Apple approved the version on 27 December 2026: the owner shared Apple's email saying "Review of your submission has been completed. It is now eligible for distribution" for App Version 1.0 for iOS (submission 2d0dbcca-b891-45e1-a779-75cc9816fb04). The approved build is build 9, so it does not include tap to stop (build 10). Manual release was chosen at submission, so the app should stay off the App Store until the owner releases it; the status page in App Store Connect was not read after the approval (the browser was signed out), so this is recorded from the email only. The owner clicked Release This Version on 28 December 2026. The public page https://apps.apple.com/app/nirvaish-studio/id6850789663 was read the same day (United States storefront) and shows Nirvaish Studio, free, Photo & Video, age 4+, 3 MB, iOS 18.0 or later, "Data Not Collected"; other storefronts and a download from the App Store on an iPhone were not checked.**

The verdict written on 24 December 2026 was: **NO-GO for the App Store today. GO for testing on your iPhone with build 1.0.0 (8).**

Nothing found in the code blocks a release. What blocks it is outside the code:

| # | Blocker | Who |
|---|---|---|
| 1 | Partly cleared. The owner reported on 24 December 2026 that Edit Doctor, MultiPublish and the rest of build 8 work on their iPhone. Still open: it is one phone and one person, with no timings, and how often Edit Doctor's "dark" and "out of focus" notes are wrong on real footage is unknown | Owner, with `docs/IPHONE_TEST_CHECKLIST.md` |
| 2 | Cleared on 24 December 2026. Privacy policy: https://vaibhavmanchekar.com/nirvaish-studio/privacy. Support: https://vaibhavmanchekar.com/nirvaish-studio/support. Both are on the owner's site and both addresses were entered and saved in App Store Connect on 24 December 2026 (read back after a reload). The owner published the privacy label "Data Not Collected" the same day, and the description, keywords and five iPhone screenshots are on the 1.0 version page; nothing has been submitted for review | Owner |
| 3 | Partly cleared on 24 December 2026: nine screenshots from the owner's iPhone are uploaded, Private Studio among them. None shows MultiPublish, and the editor one shows a child cycling and shop signs | Owner, on the iPhone: the MultiPublish screen, and a decision on the editor picture |
| 4 | The privacy policy and terms are drafts a lawyer has not read | Legal review |
| 5 | Cleared on 24 December 2026. The owner declared non-trader under the EU Digital Services Act; App Store Connect shows the regulation as Active for 27 countries or regions and no contact details are shown publicly. To be redone if the app ever charges. Whether non-trader is the right reading stays on the lawyer's list | Owner |
| 6 | The upload key has the Admin role and is not behind an approval gate | Owner, on GitHub and App Store Connect |

Not blockers, but decide before release (the price is decided: free, set in App Store Connect on 24 December 2026): the redrawn icon in build 9 (drawn by script; the owner should look at it on the phone), whether the public repository should carry a licence, and whether to remove a personal name from one document's properties.

## What was done

| Area | Result |
|---|---|
| Checkpoint | Tag `stable-build6` on the commit that build 6 was made from. Work was done on the branch `release-hardening` and moved to `main` only after a full pass |
| Security review | No critical or high findings. 4 medium, 6 low, 1 informational. 7 fixed in code or configuration, 2 partly (one needs the owner, one has a small part left), 1 accepted and disclosed, 1 open for the owner. `docs/SECURITY_AUDIT.md` |
| Privacy | The app has no networking code, and every build now fails if any is added. Privacy manifest corrected for a new use. Policy, terms, retention, AI disclosure and App Store answers drafted in `docs/legal/` |
| Licences | No third-party code, fonts, sounds or images are shipped. SBOM and register written by hand from the source. No scanner was run |
| Competitors | Eight products compared from public pages. No feature of this app can be called a first or an only. `docs/COMPETITOR_RESEARCH.md` |
| Innovation | Ten proposals scored; three built (below), seven left for later with reasons. `docs/INNOVATION_REPORT.md` |
| Tests | Run 51538876954: 311 unit tests, 27 on-screen tests, 3 Pan & Zoom tests, layout tests on a small and a large iPhone, and the Release archive. All passed, none skipped. `docs/TEST_RESULTS.md` |
| Stress | A project of 300 clips and 60 titles through the new features. Simulator only |
| App Store and marketing | Listing draft updated; marketing text in English, Hindi and Marathi with an evidence table. Hindi and Marathi need a native reader |

## The three features

| Feature | Built | Tested in simulator | On an iPhone | Main limitation |
|---|---|---|---|---|
| Edit Doctor, with the export check | Yes | Yes | No | "Dark" limit set by arithmetic; the focus limit was tried on 98 stretches of real video on a PC (none flagged as they were, 81 flagged after heavy blur), not on iPhone footage; it samples three frames per clip |
| MultiPublish ("Versions for other platforms") | Yes | Yes | No | A centred crop; it does not find the subject. Versions copy the videos |
| Private Studio, with the in-app policy | Yes | Yes | No | A statement and a status page, not extra protection |

## Builds

| Build | Holds | State |
|---|---|---|
| 1.0.0 (6) | Light and dark editor | On TestFlight; the owner confirmed it on their iPhone |
| 1.0.0 (7) | Darker grey labels | On TestFlight (run 51510871369) |
| 1.0.0 (8) | Everything in this report | Uploaded to TestFlight by run 51552365399 from commit 5ea5c09. The owner installed it and reported on 24 December 2026 that Edit Doctor, MultiPublish and everything else in it work on their iPhone |
| 1.0.0 (9) | Build 8 plus: the in-app privacy text brought into step with the published policy, a redrawn icon, no change to how any tool behaves | Uploaded to TestFlight on 24 December 2026 by run 51641573190 (second attempt; the first found no free GitHub machine) from commit 5418d2d, after run 51631319039 passed 311 unit tests, 27 on-screen tests, 3 Pan & Zoom tests and the layout tests. The run before it, 51623254296, failed one on-screen test (the accessibility report lost a tap after an audit); the test now sends the tap again, which the passing run did not need. The owner said on 25 December 2026 that they installed it (no detail on what was checked), and it replaced build 8 on the App Store version the same day (read back after a reload) |
| 1.0.0 (10) | Build 9 plus one change: a tap on the timeline while the video plays stops it at the tapped moment and selects the tapped item (asked for after a tester reported that the video kept playing) | Uploaded to TestFlight on 26 December 2026 by run 51958307355 (second attempt; the first found no free GitHub machine) from commit 057d730, after run 51951383563 passed 316 unit tests, 28 on-screen tests, the Pan & Zoom tests and the layout tests, all in simulators. The owner installed it on their iPhone on 27 December 2026 and reported that tap to stop works; no measurements were taken. The version with App Review still carries build 9. |
| 1.0.1 (11) | The first update after the App Store release of build 9. Same code as build 10 with the version number raised to 1.0.1, so compared with the released app it adds tap to stop on the timeline | Uploaded to TestFlight on 28 December 2026 by run 52286349267 from commit e4b0bfc (the log shows build number 11 and "Upload succeeded"; the version number 1.0.1 comes from the project file at that commit). Before it, run 52269887899 passed on its third attempt with 316 unit tests, 28 on-screen tests, the Pan & Zoom tests and the layout tests, all in simulators; the first two attempts ran no tests because GitHub had no free Mac machine. Not yet installed on an iPhone. On 29 December 2026 the 1.0.1 version record was created in App Store Connect (status "Prepare for Submission"), the "What's New" text was saved and build 11 was attached; the build picker listed it as version 1.0.1, and the page was read back after a reload (manual release, all users at once, keep existing rating). The owner clicked Add for Review on 29 December 2026; the version page read afterwards shows "1.0.1 Waiting for Review" beside "1.0 Ready for Distribution". |

## What was not done, and why

- **Real-iPhone testing, battery, heat, memory, 4K, long exports.** These need the phone and a person. No performance figure in this report is an iPhone figure.
- **Before-and-after performance comparison.** No performance work was done in this round, so there is nothing to compare. The figures recorded are single measurements on a shared build machine.
- **Dynamic security testing** (debugger, modified phone, traffic capture). Not possible from here. The review was of the source, the build and the repository.
- **An automated licence or vulnerability scanner.** There are no packages for one to read.
- **Accessibility check of the four new screens.** They are not yet in the automated audit; the existing screens show 141 remarks, mostly contrast and text that stops growing.
- **Demo recordings and screenshots from an iPhone.** None exist. The folder holds simulator material, labelled as such.
- **Android, and the seven other proposals.** Out of scope for this round by instruction.

## Questions for a lawyer

1. Is the privacy policy adequate under India's DPDP Act and, if the app is offered there, the GDPR and US state laws, given that the publisher receives no data?
2. Do the terms need a governing-law clause and a liability cap that holds in India, and should Apple's standard licence be used instead?
3. Is naming Instagram, YouTube and WhatsApp as export shapes acceptable descriptive use, in the app and in advertising?
4. Does declaring trader status in the EU, with a public address and phone number, suit a sole publisher, or should the EU be left out at first?
5. Does a year-end encryption self-classification report apply to an app that uses none of its own?

## Owner's list, in order

1. Install build 8 from TestFlight and go through the new section of `docs/IPHONE_TEST_CHECKLIST.md`.
2. Have the Marathi and Hindi marketing text read by a native editor.
3. Publish the privacy policy and a support page; give the two addresses.
4. Make App Store screenshots on the iPhone with real footage.
5. On GitHub: put the three Apple values in an Environment with a required reviewer. In App Store Connect: try an App Manager key again.
6. Decide icon, repository licence (price decided: free; EU status declared: non-trader).
7. Take the legal questions to a lawyer.

## Where things are

`NirvaishStudio_Final_Release/` in the project folder holds a copy of every document named here, the source at this commit, and the logs, screenshots and sample exports from run 51538876954. It holds no installable app and no signing material; the reason is in its `App_Build/README.md`.
