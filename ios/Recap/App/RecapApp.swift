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
        let inProgressRoot = support.appending(path: "InProgress", directoryHint: .isDirectory)
        let meetingsWriter = MeetingFolderWriter(root: MeetingFolder.meetingsRoot())
        let store = RecordingStore(
            capture: EngineAudioCapture(),
            audioSession: SystemAudioSession(),
            liveActivity: ActivityKitController(),
            inProgressRoot: inProgressRoot,
            writer: meetingsWriter
        )
        _store = State(initialValue: store)

        // Rescue what a kill or a crash left behind, before the list shows and before a start is accepted.
        let scanner = RecoveryScanner(
            root: inProgressRoot,
            writer: meetingsWriter,
            track: { name, properties in Task { @MainActor in Analytics.track(name, properties) } }
        )
        let skip = Set([store.activeSessionID].compactMap { $0 })
        store.holdStarts(until: Task {
            _ = await scanner.scan(excluding: skip)
            await store.clearOrphans()
        })

        // The Live Activity's Stop button runs in this process and finds the recorder through the coordinator.
        let coordinator = RecordingStopCoordinator()
        coordinator.install { await store.stop(reason: .live_activity) }
        AppDependencyManager.shared.add(dependency: coordinator)
        let resumer = RecordingResumeCoordinator()
        resumer.install { await store.resume(source: "live_activity") }
        AppDependencyManager.shared.add(dependency: resumer)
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
