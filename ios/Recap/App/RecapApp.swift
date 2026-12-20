import AppIntents
import SwiftUI
import UIKit

/// How many unfinished recordings the launch-time rescue turned into meetings.
@MainActor @Observable
final class LaunchRecovery {
    var count = 0
}

@main
struct RecapApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var router = AppRouter.State()
    @State private var wasInBackground = false
    @AppStorage(OnboardingModel.completedKey) private var onboardingCompleted = false
    @State private var store: RecordingStore
    @State private var recovery = LaunchRecovery()
    @State private var library: MeetingLibrary
    @State private var listModel: MeetingListModel
    @State private var folderModel: OneDriveFolderModel
    @State private var handoff: HandoffCoordinator
    private let starter: IntentStartCoordinator

    init() {
        Analytics.configure()
        Analytics.track("app_opened", (["launch": "cold", "build_number": BuildInfo.current.build] as [String: any Sendable]).merging(AccessibilitySnapshot.current.properties) { first, _ in first })

        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let expectedFolder = Bundle.main.infoString("OneDriveFolderName")
        let folderBookmark = FolderBookmark(store: FileBookmarkStore(directory: support))
        let folderModel = OneDriveFolderModel(
            bookmark: folderBookmark,
            expectedName: expectedFolder.isEmpty ? OneDriveFolderModel.fallbackName : expectedFolder)
        folderModel.refresh()
        _folderModel = State(initialValue: folderModel)
        let folderChosen: () -> Bool = { if case .ready = folderModel.state { true } else { false } }
        // For the banner: a bookmark is saved, even if it can no longer be reached.
        let folderSaved: () -> Bool = { folderModel.state != .notChosen }
        let folderLost: () -> Bool = { if case .lost = folderModel.state { true } else { false } }

        // Every stopped meeting is copied into the chosen OneDrive folder; the queue survives restarts.
        let handoff = HandoffCoordinator(
            target: FolderTarget(bookmark: folderBookmark),
            store: HandoffQueueStore(directory: support),
            libraryRoot: MeetingFolder.meetingsRoot()
        )
        _handoff = State(initialValue: handoff)
        handoff.start()
        MeetingShareItems.purgeTemporary()

        let inProgressRoot = support.appending(path: "InProgress", directoryHint: .isDirectory)
        let meetingsWriter = MeetingFolderWriter(root: MeetingFolder.meetingsRoot())
        let store = RecordingStore(
            capture: EngineAudioCapture(),
            audioSession: SystemAudioSession(),
            liveActivity: ActivityKitController(),
            inProgressRoot: inProgressRoot,
            writer: meetingsWriter,
            folderChosen: folderChosen
        )
        _store = State(initialValue: store)
        let library = MeetingLibrary()
        _library = State(initialValue: library)
        _listModel = State(initialValue: MeetingListModel(store: library, handoff: handoff, folderChosen: folderSaved, folderLost: folderLost))

        // Rescue what a kill or a crash left behind, before the list shows and before a start is accepted.
        let scanner = RecoveryScanner(
            root: inProgressRoot,
            writer: meetingsWriter,
            track: { name, properties in Task { @MainActor in Analytics.track(name, properties) } }
        )
        let skip = Set([store.activeSessionID].compactMap { $0 })
        let recovery = LaunchRecovery()
        _recovery = State(initialValue: recovery)
        store.holdStarts(until: Task {
            recovery.count = await scanner.scan(excluding: skip).count
            // Rescued meetings are on disk now, whatever the first reload saw; a scan that found nothing reloads too.
            library.reload()
            await store.clearOrphans()
        })

        // The Live Activity's Stop button runs in this process and finds the recorder through the coordinator.
        let coordinator = RecordingStopCoordinator()
        coordinator.install { await store.stop(reason: .live_activity) }
        AppDependencyManager.shared.add(dependency: coordinator)
        // The Control Center switch stops through its own bridge, counted as `control`.
        let controlStopper = RecordingControlStopCoordinator()
        controlStopper.install { await store.stop(reason: .control) }
        AppDependencyManager.shared.add(dependency: controlStopper)
        let resumer = RecordingResumeCoordinator()
        resumer.install { await store.resume(source: "live_activity") }
        AppDependencyManager.shared.add(dependency: resumer)

        // Start from outside the app: Siri, Shortcuts, the Action button, Control Center, widgets, links.
        let starter = IntentStartCoordinator(
            recorder: store,
            isLocked: { !UIApplication.shared.isProtectedDataAvailable },
            track: { name, properties in Analytics.track(name, properties) },
            showTapToStart: { await TapToStartCard.show() }
        )
        self.starter = starter
        let startBridge = RecordingStartCoordinator()
        startBridge.install(
            start: { source, foregrounded in
                let outcome = await starter.start(source: source, foregrounded: foregrounded)
                // A tap on the card while a recording already runs is answered by ending it too.
                if outcome == .ignored { await TapToStartCard.end() }
                return outcome
            },
            foregroundFailed: { source in await starter.foregroundFailed(source: source) }
        )
        AppDependencyManager.shared.add(dependency: startBridge)
        let pauser = RecordingPauseCoordinator()
        pauser.install {
            switch PauseToggle.action(for: await store.state) {
            case .pause: await store.pause()
            case .resume: await store.resume(source: "live_activity")
            case .nothing: break
            }
        }
        AppDependencyManager.shared.add(dependency: pauser)

        #if DEBUG
        OneDriveSpike.shared.observeStops()
        #endif
    }

    @ViewBuilder private var homeView: some View {
        #if DEBUG
        MeetingListView(model: listModel, isRecording: store.state != .idle, diagnosticsStore: store,
                         onDefaultLanguageChange: { store.setLanguageHint($0) })
        #else
        MeetingListView(model: listModel, isRecording: store.state != .idle,
                         onDefaultLanguageChange: { store.setLanguageHint($0) })
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let launch = UITestLaunch.current {
                UITestFixtureRoot(launch: launch)
            } else {
                appRoot
            }
            #else
            appRoot
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                wasInBackground = true
            case .active:
                folderModel.refresh()
                handoff.kick(.foreground)
                if wasInBackground {
                    wasInBackground = false
                    Analytics.track("app_opened", (["launch": "warm", "build_number": BuildInfo.current.build] as [String: any Sendable]).merging(AccessibilitySnapshot.current.properties) { first, _ in first })
                }
            default:
                break
            }
        }
    }

    private var appRoot: some View {
            homeView
                .task {
                    library.reload()
                    folderModel.refresh()
                }
                .onChange(of: store.state) { _, state in if state == .idle { library.reload() } }
                .environment(folderModel)
                .environment(handoff)
                .overlay { RecordFlowView(store: store, recoveredCount: recovery.count) }
                .tint(RecapColor.accent)
                .fullScreenCover(isPresented: Binding(
                    get: { OnboardingModel.shouldPresent(completed: onboardingCompleted, recording: store.state != .idle) },
                    set: { _ in })) {
                    OnboardingHost(folderChosen: { if case .ready = folderModel.state { true } else { false } })
                        .environment(folderModel)
                        .tint(RecapColor.accent)
                }
                .onOpenURL { url in
                    let route = AppRouter.route(url, scheme: AppRouter.bundleScheme)
                    router.lastRoute = route
                    if case .meeting = route {
                        library.reload()
                        listModel.open(route: route)
                    }
                    if route == .record {
                        // The app is on screen, so the lock question is settled; a start while recording is ignored.
                        let source = AppRouter.source(for: url)
                        Task {
                            if await starter.start(source: source, foregrounded: true) == .ignored { await TapToStartCard.end() }
                        }
                    }
                }
        }
}
