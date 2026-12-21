import SwiftUI
import UIKit

/// Colours and small shared pieces of the Nirvaish Studio look.
enum Theme {
    /// Warm saffron used for the playhead, selection and primary actions.
    static let accent = Color(red: 0.98, green: 0.62, blue: 0.16)
    static let editorBackground = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let panel = Color(red: 0.13, green: 0.13, blue: 0.16)
    static let clipFill = Color(red: 0.20, green: 0.21, blue: 0.26)
    static let cornerRadius: CGFloat = 12
}

@MainActor
enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
