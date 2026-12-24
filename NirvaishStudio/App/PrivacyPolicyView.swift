import SwiftUI

/// The privacy policy, readable inside the app without the internet. The
/// same text is published at the address given on the App Store page; keep
/// the two in step (docs/legal/PRIVACY_POLICY.md).
struct PrivacyPolicyView: View {
    struct Part: Identifiable {
        let id: String
        let title: String
        let text: String
    }

    static let effective = "24 December 2026"

    static let parts: [Part] = [
        Part(
            id: "about", title: "About this policy",
            text: "Nirvaish Studio is a video editor for iPhone, published by Vaibhav Manchekar. This page is about the app."
        ),
        Part(
            id: "collect", title: "What we collect",
            text: "Nothing. Nirvaish Studio has no account, no advertising, no analytics and no tracking. It contains no code that sends information to us or to anyone else, so we never receive your videos, photos, recordings, projects or anything about how you use the app."
        ),
        Part(
            id: "stored", title: "What is stored on your iPhone",
            text: "Videos, photos and sound you add are copied into the project inside the app, with the project itself, small preview pictures, finished exports until you delete them, and your choice of theme. The originals in Photos or Files are not changed."
        ),
        Part(
            id: "permissions", title: "What the app asks to use",
            text: "The microphone, only while you record a voice-over. Speech recognition, only to make captions from a clip's sound; this is done on the iPhone. Adding to Photos, only to save a finished video. Each is asked for when you first use that feature, and each can be refused or changed later in iPhone Settings. The app works without them. The camera, your location, your contacts and tracking are never asked for."
        ),
        Part(
            id: "leaves", title: "When your videos leave the app",
            text: "Only when you save a finished video to Photos or share it. From then on the place you chose handles it under its own terms. If you back up your iPhone to iCloud or a computer, the backup includes the app's projects; that backup belongs to you and we cannot see it."
        ),
        Part(
            id: "keep", title: "Keeping and deleting",
            text: "Your work stays until you delete it. Deleting a project removes its copies of your videos. Settings has a button that deletes finished exports. Deleting the app removes everything it holds. Because we hold nothing, there is nothing for us to delete, correct or hand over."
        ),
        Part(
            id: "children", title: "Children",
            text: "The app collects nothing from anyone, whatever their age."
        ),
        Part(
            id: "apple", title: "Apple",
            text: "Apple may give us totals such as how many times the app was downloaded, and crash reports from people who chose to share them with developers. These come from Apple under Apple's privacy policy and do not contain your videos."
        ),
        Part(
            id: "write", title: "If you write to us",
            text: "If you send a message through the support page (vaibhavmanchekar.com/nirvaish-studio/support), we receive what you enter in the form and use it only to answer you. The website's own policy (vaibhavmanchekar.com/privacy) says how those messages are kept. The app does not open either page for you."
        ),
        Part(
            id: "changes", title: "Changes",
            text: "If a later version of the app changes any of this, this page and the published policy will change first, with a new date."
        ),
    ]

    var body: some View {
        Form {
            Section {
                Text("In effect from \(Self.effective).")
                    .foregroundStyle(Theme.subtle)
            }
            ForEach(Self.parts) { part in
                Section(part.title) {
                    Text(part.text)
                        .accessibilityIdentifier("policy.\(part.id)")
                }
            }
        }
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
