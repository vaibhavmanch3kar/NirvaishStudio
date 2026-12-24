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
    /// The editor follows the phone's light or dark setting, like the rest
    /// of the app, so each of its surfaces has a colour for both.
    private static func adaptive(dark: (CGFloat, CGFloat, CGFloat), light: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
    static let editorBackground = adaptive(dark: (0.05, 0.07, 0.11), light: (0.94, 0.96, 0.98))
    static let panel = adaptive(dark: (0.10, 0.13, 0.19), light: (0.97, 0.98, 1.00))
    /// The narrow strip of controls at the side of the landscape editor.
    static let rail = adaptive(dark: (0.07, 0.09, 0.14), light: (0.90, 0.92, 0.96))
    static let clipFill = adaptive(dark: (0.17, 0.21, 0.29), light: (0.78, 0.82, 0.89))
    /// Icons, labels and thin lines drawn straight on the editor's surfaces:
    /// white in the dark theme, near-black in the light one.
    static let ink = adaptive(dark: (1, 1, 1), light: (0.08, 0.10, 0.15))
    /// Supporting text: hints, read-outs and captions under controls. An
    /// opaque colour, not the system's see-through grey, so it keeps about
    /// 7:1 against the light panels and 9:1 against the dark ones.
    static let subtle = adaptive(dark: (0.74, 0.78, 0.85), light: (0.30, 0.34, 0.42))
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
