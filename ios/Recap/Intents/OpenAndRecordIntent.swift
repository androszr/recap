import AppIntents

/// The fallback for a locked phone: opens the app, then starts through the same coordinator.
struct OpenAndRecordIntent: AppIntent {
    static let title: LocalizedStringResource = "Open and record"
    static let description = IntentDescription("Opens the app and starts recording a meeting.")
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "Start source", default: .shortcut)
    var source: RecordingSource

    /// Resolved in the app process only; the widget build never reads it.
    @Dependency var coordinator: RecordingStartCoordinator

    init() {}

    init(source: RecordingSource) {
        self.source = source
    }

    func perform() async throws -> some IntentResult {
        _ = await coordinator.start(source: source, foregrounded: true)
        return .result()
    }
}
