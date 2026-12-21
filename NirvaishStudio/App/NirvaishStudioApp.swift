import SwiftUI

@main
struct NirvaishStudioApp: App {
    @State private var store = ProjectStore()
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue

    var body: some Scene {
        WindowGroup {
            ProjectListView()
                .environment(store)
                .tint(Theme.accent)
                .preferredColorScheme(AppearanceSetting(rawValue: appearance)?.colorScheme)
        }
    }
}

enum AppearanceSetting: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Match the device"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
