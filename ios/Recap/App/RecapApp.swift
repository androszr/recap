import SwiftUI

@main
struct RecapApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.State()
    @State private var wasInBackground = false

    init() {
        Analytics.configure()
        Analytics.track("app_opened", ["launch": "cold"])
    }

    var body: some Scene {
        WindowGroup {
            HomePlaceholderView()
                .onOpenURL { url in
                    router.lastRoute = AppRouter.route(url, scheme: AppRouter.bundleScheme)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                wasInBackground = true
            case .active:
                if wasInBackground {
                    wasInBackground = false
                    Analytics.track("app_opened", ["launch": "warm"])
                }
            default:
                break
            }
        }
    }
}
