import Foundation

// Private Studio: the plain statements the app makes about where the user's
// work is, and the words for each permission. Kept as data so the page and
// the tests read the same text. Every statement here must stay true of the
// code; the build fails if networking code is added (see ci.yml).

/// What the user has answered to one of iOS's permission questions.
enum PermissionState: Equatable, Sendable {
    case notAsked
    case allowed
    case refused
    /// Switched off by Screen Time or a device profile.
    case restricted

    var title: String {
        switch self {
        case .notAsked: return "Not asked yet"
        case .allowed: return "Allowed"
        case .refused: return "Not allowed"
        case .restricted: return "Restricted on this iPhone"
        }
    }
}

struct PrivacyStatement: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
}

struct PermissionUse: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// What it is for, and when iOS asks.
    let detail: String
}

enum PrivateStudio {
    static let summary = "Everything in Nirvaish Studio works without the internet. The app has no account, no advertising, no tracking and no code that sends anything anywhere."

    static let statements: [PrivacyStatement] = [
        PrivacyStatement(
            id: "onPhone", title: "Your projects stay on this iPhone",
            detail: "Videos, photos and sound you add are copied into the project, inside the app. The originals in Photos or Files are never changed.",
            symbol: "iphone"
        ),
        PrivacyStatement(
            id: "offline", title: "Every tool works offline",
            detail: "Editing, titles, filters, transitions, Pan & Zoom, Edit Doctor and exporting all run on the iPhone. Aeroplane mode changes nothing.",
            symbol: "wifi.slash"
        ),
        PrivacyStatement(
            id: "captions", title: "Captions are recognised on the iPhone",
            detail: "Speech is turned into captions by the iPhone itself. Only languages the iPhone can recognise without the internet are offered.",
            symbol: "captions.bubble"
        ),
        PrivacyStatement(
            id: "noTraining", title: "Nothing is used to train anything",
            detail: "The app's makers never receive your videos, so they cannot look at them, share them or train software on them.",
            symbol: "lock.shield"
        ),
    ]

    /// The only ways a video leaves the app, each started by the user.
    static let leaving: [PrivacyStatement] = [
        PrivacyStatement(
            id: "share", title: "When you save or share a finished video",
            detail: "Save to Photos and Share hand the exported file to the place you choose. What happens to it there is up to that app.",
            symbol: "square.and.arrow.up"
        ),
        PrivacyStatement(
            id: "backup", title: "iPhone backups",
            detail: "If you back up this iPhone to iCloud or a computer, the backup includes the app's projects, as it does for other apps. That is your backup, under your Apple account; the app's makers cannot see it.",
            symbol: "arrow.clockwise.icloud"
        ),
    ]

    static let permissions: [PermissionUse] = [
        PermissionUse(
            id: "microphone", title: "Microphone",
            detail: "Only to record a voice-over. Asked the first time you tap Record."
        ),
        PermissionUse(
            id: "speech", title: "Speech recognition",
            detail: "Only to make captions from a clip's sound, on the iPhone. Asked the first time you make captions."
        ),
        PermissionUse(
            id: "photos", title: "Add to Photos",
            detail: "Only to save a finished video. The app can add to your library but cannot read it; videos you pick come through the system picker."
        ),
    ]

    /// Things the app does not ask for at all.
    static let neverAsked = "Camera, location, contacts and tracking are never asked for."
}
