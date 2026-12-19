import AppIntents

/// The bridge between the Live Activity's Stop button and the recorder.
/// It is compiled into the widget extension too, which cannot see `RecordingStore`, so the
/// intent holds only this coordinator; the app gives it the real stop action at launch.
final class RecordingStopCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (@Sendable () async -> Void)?

    func install(_ action: @escaping @Sendable () async -> Void) {
        lock.withLock { self.action = action }
    }

    func stop() async {
        let current = lock.withLock { action }
        await current?()
    }
}

struct StopRecordingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop recording"
    static let openAppWhenRun = false

    /// Resolved in the app process only; the widget build never reads it.
    @Dependency var coordinator: RecordingStopCoordinator

    init() {}

    func perform() async throws -> some IntentResult {
        await coordinator.stop()
        return .result()
    }
}
