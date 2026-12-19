import AppIntents
import SwiftUI

@main
struct RecapApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.State()
    @State private var wasInBackground = false
    @State private var store: RecordingStore

    init() {
        Analytics.configure()
        Analytics.track("app_opened", ["launch": "cold"])

        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let store = RecordingStore(
            capture: EngineAudioCapture(),
            audioSession: SystemAudioSession(),
            liveActivity: ActivityKitController(),
            inProgressRoot: support.appending(path: "InProgress", directoryHint: .isDirectory),
            writer: MeetingFolderWriter(root: MeetingFolder.meetingsRoot())
        )
        _store = State(initialValue: store)

        // The Live Activity's Stop button runs in this process and finds the recorder through the coordinator.
        let coordinator = RecordingStopCoordinator()
        coordinator.install { await store.stop(reason: .live_activity) }
        AppDependencyManager.shared.add(dependency: coordinator)
    }

    var body: some Scene {
        WindowGroup {
            HomePlaceholderView()
                .safeAreaInset(edge: .bottom) { RecorderPanel(store: store) }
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
