# Licence register and dependency inventory

Made on 24 December 2026 by reading the import statements of every source file, the Xcode project and the workflow files. The machine-readable list is `docs/SBOM.cdx.json` (CycloneDX 1.5). **No automated licence scanner was run**; with no package manager and no third-party code there was nothing for one to scan.

## Shipped inside the app

| Item | Source | Licence | Notes |
|---|---|---|---|
| The app's own Swift code | Written for this project | The owner's | The public repository has **no licence file**, so by default all rights are reserved. Decide whether that is intended |
| App icon | Drawn for this project | The owner's | – |
| Privacy manifest | Written for this project | The owner's | – |

Nothing else is shipped: no third-party library, font, image, sound, template, sticker, music or model.

## Used from iOS, not shipped

| Item | Supplier | Terms | Notes |
|---|---|---|---|
| Foundation, SwiftUI, UIKit, Observation, AVFoundation, CoreMedia, CoreVideo, CoreImage, CoreGraphics, ImageIO, Metal, Speech, Photos, PhotosUI, CoreTransferable, UniformTypeIdentifiers | Apple | Apple Developer Program License Agreement; Xcode and Apple SDKs Agreement | System frameworks |
| System fonts (text is drawn with the iPhone's own fonts) | Apple | As above | No font file is bundled |
| SF Symbols (the icons on buttons) | Apple | SF Symbols licence: may be used in apps on Apple platforms; may not be used in app icons, logos or trademarks | The app icon does not use them. Marketing artwork must not use them as a logo |
| H.264 and HEVC encoding | Apple's encoders in iOS | Provided by the platform | The app ships no codec. Whether distributing videos commercially needs anything further is not a question about the app |

## Build only, not shipped

| Item | Version | Licence |
|---|---|---|
| Xcode and the iOS SDK on GitHub's Mac | 26.x | Apple's agreements |
| actions/checkout | v4, pinned to commit 11d5960 | MIT |
| actions/upload-artifact | v4, pinned to commit ea165f8 | MIT |
| GitHub-hosted macOS runner | macos-15 | GitHub's terms |

## Names of other companies

"Instagram", "YouTube", "WhatsApp" and similar names appear as labels for shapes those services accept. They are used descriptively; the terms of use and the App Store listing should say the app is not affiliated with them. No logo of another company is used.

## Rule for the future

Before any dependency, font, sound, template or image is added: record its name, version, source, licence and where it is used here and in `THIRD_PARTY_NOTICES.md`, and add it to the SBOM. GPL and LGPL code is not to be added without the owner's approval.
