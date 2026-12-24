import SwiftUI

@main
struct NirvaishStudioApp: App {
    @State private var store = NirvaishStudioApp.makeStore()
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue

    var body: some Scene {
        WindowGroup {
            ProjectListView()
                .environment(store)
                .tint(Theme.accent)
                .preferredColorScheme(AppearanceSetting(rawValue: appearance)?.colorScheme)
                .task {
                    #if DEBUG
                    await UITestSupport.seedIfAsked(store)
                    #endif
                }
        }
    }

    @MainActor
    private static func makeStore() -> ProjectStore {
        // Working files left by a run that was closed mid-task.
        Housekeeping.sweepWorkingFiles()
        #if DEBUG
        return ProjectStore(rootURL: UITestSupport.makeStoreURL())
        #else
        return ProjectStore()
        #endif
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
