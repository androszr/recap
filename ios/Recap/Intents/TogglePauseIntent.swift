import AppIntents

/// The bridge between the Live Activity's Pause button and the recorder; same shape as the Stop one.
final class RecordingPauseCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (@Sendable () async -> Void)?

    func install(_ action: @escaping @Sendable () async -> Void) {
        lock.withLock { self.action = action }
    }

    func toggle() async {
        let current = lock.withLock { action }
        await current?()
    }
}

/// Pause when recording, resume when paused or waiting after a call, nothing otherwise.
/// `AudioRecordingIntent` too, because resuming restarts the microphone from a locked phone.
struct TogglePauseIntent: AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or resume recording"

    /// Resolved in the app process only; the widget build never reads it.
    @Dependency var coordinator: RecordingPauseCoordinator

    init() {}

    func perform() async throws -> some IntentResult {
        await coordinator.toggle()
        return .result()
    }
}
