import AppIntents

/// What a start from outside the app came to.
enum StartOutcome: Sendable, Equatable { case started, needsForeground, ignored, fellBack, failed }

/// The bridge between the start intents and the recorder. The intents are compiled into the widget
/// extension too, which cannot see `RecordingStore`; the app installs the real actions at launch.
final class RecordingStartCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var start: (@Sendable (RecordingSource, Bool) async -> StartOutcome)?
    private var foregroundFailed: (@Sendable (RecordingSource) async -> Void)?

    func install(
        start: @escaping @Sendable (RecordingSource, Bool) async -> StartOutcome,
        foregroundFailed: @escaping @Sendable (RecordingSource) async -> Void
    ) {
        lock.withLock {
            self.start = start
            self.foregroundFailed = foregroundFailed
        }
    }

    func start(source: RecordingSource, foregrounded: Bool) async -> StartOutcome {
        let current = lock.withLock { start }
        return await current?(source, foregrounded) ?? .failed
    }

    func foregroundFailed(source: RecordingSource) async {
        let current = lock.withLock { foregroundFailed }
        await current?(source)
    }
}

/// Starts a meeting from Siri, Shortcuts, the Action button or Control Center.
/// `AudioRecordingIntent` lets the microphone start without the app on screen.
struct StartRecordingIntent: AudioRecordingIntent {
    static let title: LocalizedStringResource = "Start meeting"
    static let description = IntentDescription("Starts recording a meeting.")
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Start source", default: .shortcut)
    var source: RecordingSource

    /// Resolved in the app process only; the widget build never reads it.
    @Dependency var coordinator: RecordingStartCoordinator

    init() {}

    init(source: RecordingSource) {
        self.source = source
    }

    func perform() async throws -> some IntentResult {
        let outcome = await coordinator.start(source: source, foregrounded: false)
        if outcome == .needsForeground {
            do {
                try await continueInForeground(nil, alwaysConfirm: false)
            } catch {
                // Never a silent no-op: the Lock Screen gets a "Tap to start" card.
                await coordinator.foregroundFailed(source: source)
                return .result()
            }
            _ = await coordinator.start(source: source, foregrounded: true)
        }
        return .result()
    }
}
