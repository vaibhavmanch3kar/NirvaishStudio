import SwiftUI
import UIKit

/// Colours and small shared pieces of the Nirvaish Studio look.
enum Theme {
    /// Teal used for the selection and primary actions, on midnight blue.
    /// On a light background bright teal is too pale to read as text, so
    /// the light theme uses a deeper one.
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.25, green: 0.86, blue: 0.82, alpha: 1)
            : UIColor(red: 0.00, green: 0.40, blue: 0.45, alpha: 1)
    })
    /// Behind white text on filled buttons, in either theme.
    static let accentStrong = Color(red: 0.00, green: 0.40, blue: 0.45)
    static let editorBackground = Color(red: 0.05, green: 0.07, blue: 0.11)
    static let panel = Color(red: 0.10, green: 0.13, blue: 0.19)
    /// The narrow strip of controls at the side of the landscape editor.
    static let rail = Color(red: 0.07, green: 0.09, blue: 0.14)
    static let clipFill = Color(red: 0.17, green: 0.21, blue: 0.29)
    static let textItem = Color(red: 0.45, green: 0.33, blue: 0.78)
    static let imageItem = Color(red: 0.16, green: 0.52, blue: 0.60)
    static let videoItem = Color(red: 0.62, green: 0.30, blue: 0.36)
    static let audioItem = Color(red: 0.17, green: 0.50, blue: 0.33)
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
