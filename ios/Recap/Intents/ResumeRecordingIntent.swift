import AppIntents

/// The bridge between the Live Activity's Resume button and the recorder; same shape as the Stop one,
/// because this file is compiled into the widget extension too and cannot see `RecordingStore`.
final class RecordingResumeCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (@Sendable () async -> Void)?

    func install(_ action: @escaping @Sendable () async -> Void) {
        lock.withLock { self.action = action }
    }

    func resume() async {
        let current = lock.withLock { action }
        await current?()
    }
}

/// `AudioRecordingIntent` lets the microphone start again from a locked phone.
struct ResumeRecordingIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Resume recording"
    static let openAppWhenRun = false

    /// Resolved in the app process only; the widget build never reads it.
    @Dependency var coordinator: RecordingResumeCoordinator

    init() {}

    func perform() async throws -> some IntentResult {
        await coordinator.resume()
        return .result()
    }
}
