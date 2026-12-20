#if DEBUG
import SwiftUI

/// The Debug-only launch seam the accessibility UI tests drive: `-recap-ui-fixture <screen>` shows one screen on
/// fixed data (in-memory meetings, no library on disk, no microphone, no Live Activity) and
/// `-recap-color-scheme light|dark` forces the appearance. Dynamic Type comes from the standard
/// `-UIPreferredContentSizeCategoryName` argument. Compiled out of Release.
struct UITestLaunch: Equatable {
    enum Screen: Equatable {
        case list, empty, record, recording, recordingInterrupted, detail, settings, banner
        case onboarding(Int)
    }

    static let fixtureFlag = "-recap-ui-fixture"
    static let schemeFlag = "-recap-color-scheme"
    /// The number of first-run pages a fixture can show.
    static let onboardingPages = 4

    let screen: Screen
    let colorScheme: ColorScheme?

    init(screen: Screen, colorScheme: ColorScheme? = nil) {
        self.screen = screen
        self.colorScheme = colorScheme
    }

    /// Nil when no fixture is asked for or the name is unknown.
    init?(arguments: [String]) {
        guard let flag = arguments.firstIndex(of: Self.fixtureFlag), flag + 1 < arguments.count,
              let screen = Self.screen(named: arguments[flag + 1]) else { return nil }
        self.screen = screen
        if let scheme = arguments.firstIndex(of: Self.schemeFlag), scheme + 1 < arguments.count {
            colorScheme = switch arguments[scheme + 1] {
            case "light": .light
            case "dark": .dark
            default: nil
            }
        } else {
            colorScheme = nil
        }
    }

    static func screen(named name: String) -> Screen? {
        switch name {
        case "list": return .list
        case "empty": return .empty
        case "record": return .record
        case "recording": return .recording
        case "recording-interrupted": return .recordingInterrupted
        case "detail": return .detail
        case "settings": return .settings
        case "banner": return .banner
        default:
            guard name.hasPrefix("onboarding-"), let page = Int(name.dropFirst("onboarding-".count)),
                  (1...onboardingPages).contains(page) else { return nil }
            return .onboarding(page)
        }
    }

    static var current: UITestLaunch? { UITestLaunch(arguments: ProcessInfo.processInfo.arguments) }
}

/// An in-memory library: three meetings over two days, one per hand-off look.
@MainActor
private final class FixtureStore: MeetingStoring {
    var entries: [StoredMeeting]

    init(empty: Bool) {
        if empty {
            entries = []
            return
        }
        let now = Date.now
        let specs: [(TimeInterval, TimeInterval, Bool)] = [
            (-3600 * 2, 2820, false),
            (-3600 * 5, 905, true),
            (-3600 * 30, 3605, false),
        ]
        entries = specs.map { offset, length, recovered in
            let id = UUID()
            let meta = MeetingMeta(
                id: id, startedAt: now.addingTimeInterval(offset), durationS: length, recovered: recovered)
            return StoredMeeting(
                folder: URL(filePath: "/tmp/recap-fixture/\(id.uuidString)"), meta: meta,
                manifest: DoneManifest(writtenAt: now, files: []))
        }
    }

    func delete(id: UUID) throws { entries.removeAll { $0.meta.id == id } }
}

/// The screen a fixture shows, with no recorder behind it.
struct UITestFixtureRoot: View {
    let launch: UITestLaunch

    @Namespace private var namespace
    @State private var hint = LanguageHint.pl
    @State private var listModel: MeetingListModel
    @State private var onboarding: OnboardingModel?

    init(launch: UITestLaunch) {
        self.launch = launch
        let showsBanner = launch.screen == .banner
        _listModel = State(initialValue: MeetingListModel(
            store: FixtureStore(empty: launch.screen == .empty),
            folderChosen: { !showsBanner }))
        if case .onboarding(let page) = launch.screen {
            let model = OnboardingModel(
                pages: OnboardingModel.pages(inserting: .oneDrive, beforeLast: OnboardingModel.defaultPages),
                defaults: UserDefaults(suiteName: "recap.ui-fixture") ?? .standard,
                permission: FixturePermission(), track: { _, _ in })
            model.select(page - 1)
            _onboarding = State(initialValue: model)
        }
    }

    var body: some View {
        screen
            .preferredColorScheme(launch.colorScheme)
            .tint(RecapColor.accent)
    }

    private func model(_ state: RecordingStore.State) -> RecordingScreenModel {
        RecordingScreenModel(state: state, elapsed: 725, languageHint: hint, error: nil, recoveredCount: 0)
    }

    @ViewBuilder private var screen: some View {
        switch launch.screen {
        case .list, .empty, .banner:
            MeetingListView(model: listModel, isRecording: false)
                .overlay { RecordEntryView(
                    model: model(.idle), languageHint: $hint, namespace: namespace,
                    matchesGeometry: false, onRecord: {}) }
        case .record:
            RecordEntryView(model: model(.idle), languageHint: $hint, namespace: namespace, matchesGeometry: false, onRecord: {})
                .background(RecapColor.surface)
        case .recording:
            fixtureRecording(.recording)
        case .recordingInterrupted:
            fixtureRecording(.interrupted)
        case .detail:
            if let row = listModel.sections.first?.rows.first {
                NavigationStack {
                    MeetingDetailView(
                        row: row, model: listModel, isRecording: false, transition: .standard, namespace: namespace)
                }
            }
        case .settings:
            SettingsView(model: SettingsModel(
                defaults: UserDefaults(suiteName: "recap.ui-fixture") ?? .standard))
        case .onboarding:
            if let onboarding { OnboardingView(model: onboarding) }
        }
    }

    private func fixtureRecording(_ state: RecordingStore.State) -> some View {
        RecordingView(
            model: { _ in model(state) }, level: { 0.5 }, languageHint: $hint,
            namespace: namespace, matchesGeometry: false,
            onPause: {}, onResume: {}, onStop: {})
    }
}

private struct FixturePermission: MicrophonePermissionProviding {
    var status: MicPermission { .undetermined }
    func request() async -> Bool { false }
}
#endif
