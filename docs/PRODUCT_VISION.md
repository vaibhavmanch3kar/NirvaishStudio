# Product vision

Received from the owner on 22 December 2026. This sets the long-term scope. `docs/MASTER_PROMPT.md` still governs how the work is done (honest reporting, no placeholder features, Apple frameworks first, nothing uploaded without consent).

## Goal

Nirvaish Studio is to become a professional video editor for beginners and experienced creators, on iPhone first, then Android, then Windows and macOS, with its own branding, interface, assets and design.

## Platform order

1. **iPhone.** Finish, test and stabilise the native iOS app. This is the only platform being built now.
2. **Android.** A native app in its own project folder, started only after the iPhone app is complete, tested and stable.
3. **Desktop.** Explore Windows and macOS after that.

Rules that follow from this:

- Android work does not start, and the iOS work is not slowed, until the owner says the iPhone app is stable. "Stable" needs the app to have run on real iPhones, which has not happened yet.
- Each platform keeps its own source, dependencies, configuration, builds and tests. Nothing platform-specific goes in a shared folder.
- What is shared is the project file format, the feature set, the names of things and the branding. The project format is JSON with a version number (`formatVersion`, now 4) and holds no Apple-specific types, so another platform can read it. A written specification of the format is needed before Android starts.

## Feature scope

The full list of features asked for, with the state of each, is `docs/FEATURE_MATRIX.md`. Features that need money, a licence, a server or an outside service are in `docs/DEPENDENCY_RESEARCH.md`; none of those is to be built before the owner has seen the dependency and chosen.

## Quality rules

- A feature is working code or it is absent. No button that does nothing.
- Simple things stay simple for a beginner; advanced controls sit one step further in.
- Performance claims come from measurements, and measurements on a simulator are not claims about a phone.
- A feature is not called complete until it has been tested and then confirmed by a person on a real device.
