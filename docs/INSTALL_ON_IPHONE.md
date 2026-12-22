# Installing Nirvaish Studio on your iPhone

Last updated 22 December 2026.

**The full guide, with the testing checklist, troubleshooting and how to update without losing projects, is `IPHONE_INSTALL_AND_TEST_GUIDE.md`.** This page is the short version.

## Where things stand

The app builds and its tests pass on a rented Mac at GitHub, in iPhone simulators. **It cannot be put on a real iPhone yet, because an iPhone only runs apps that Apple has signed for a known developer, and this project has no Apple Developer account.** No file in this repository can be installed on a phone. The "unsigned archive" the build produces proves the app compiles for a real iPhone; a phone will refuse it.

Once you have the account, nothing in the source code has to change. You add four values to GitHub and press one button.

## The four ways, compared

| Way | What you need | Works without a Mac | Verdict |
|---|---|---|---|
| **TestFlight** | Apple Developer Program membership | Yes | **Recommended.** Install from the TestFlight app; updates arrive the same way. No device registration. |
| Ad hoc file (.ipa) | The same membership, plus your iPhone's identifier registered with Apple | Partly: the file can be made at GitHub, but putting it on the phone from Windows is awkward | More steps than TestFlight for the same result. |
| Xcode, cable to the phone | A Mac. A free Apple ID is enough, but the app stops opening after 7 days | No | Not possible here: there is no Mac. |
| Free Apple ID without a Mac | | | **Apple offers no supported way.** Third-party "sideloading" tools exist; they are not Apple's, they ask for your Apple ID password, and I do not recommend them. |

The Apple Developer Program costs 99 US dollars a year as far as I know. That figure is from memory; check the current price at developer.apple.com before paying.

## What to do (TestFlight)

Steps 1 to 4 are yours, because they need your Apple ID, your payment and your agreement to Apple's terms. I cannot do them for you.

1. **Join the Apple Developer Program.** On your iPhone, install Apple's "Apple Developer" app, sign in with your Apple ID and choose Enroll. Approval can take from minutes to a couple of days.
2. **Register the app's identifier.** At developer.apple.com, Account, Certificates, IDs and Profiles, Identifiers, add an App ID with the bundle identifier `com.nirvaish.studio`. If that identifier is taken by someone else, tell me the one you chose and I will change it in the project.
3. **Create the app's record.** At appstoreconnect.apple.com, Apps, the plus button, New App: platform iOS, name "Nirvaish Studio" (or any free name), bundle identifier as above, SKU anything such as `nirvaishstudio`.
4. **Create an API key.** In App Store Connect, Users and Access, Integrations, App Store Connect API, generate a key with the Admin role. Download the `.p8` file (it can be downloaded once only). Note the Key ID and the Issuer ID shown on that page. Your Team ID is at developer.apple.com, Account, Membership details.
5. **Give the four values to GitHub, not to me in chat.** In the repository on github.com: Settings, Secrets and variables, Actions, New repository secret. Create:
   - `APPLE_TEAM_ID`
   - `APP_STORE_CONNECT_KEY_ID`
   - `APP_STORE_CONNECT_ISSUER_ID`
   - `APP_STORE_CONNECT_KEY` (open the `.p8` file in Notepad and paste all of it)
6. **Start the build.** On github.com: Actions, "Signed build for TestFlight", Run workflow. Or tell me the secrets are in place and I will start it.
7. **Install.** In App Store Connect, TestFlight, add yourself as an internal tester. Install Apple's TestFlight app on the iPhone, open the invitation, install Nirvaish Studio. A build stays installable for 90 days.

## What is not yet known

- The signed workflow (`.github/workflows/testflight.yml`) is written but **has never run to the end**, because it needs the account. Its first run is a test of the workflow. Expect that I may need one or two rounds of fixes from its log.
- Apple checks every upload automatically and may reject it for reasons no simulator shows (icon format, missing declarations, an old build tool). If it does, the reason arrives by email and in the log.
- The app icon is a placeholder drawing. That does not block TestFlight; it should be replaced before a public release.

## After it is installed

Work through `docs/IPHONE_TEST_CHECKLIST.md`. Everything on it is something no simulator could tell us.
