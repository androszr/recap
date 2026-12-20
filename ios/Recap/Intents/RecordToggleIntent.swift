import AppIntents
import WidgetKit

/// The bridge between the Control Center switch and the recorder's stop. Compiled into the widget
/// extension too, which cannot see `RecordingStore`; the app installs the real action at launch.
final class RecordingControlStopCoordinator: @unchecked Sendable {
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

/// What the Control Center switch runs: on starts a meeting, off stops and saves it.
struct RecordToggleIntent: SetValueIntent, AudioRecordingIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Record meeting"
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Recording")
    var value: Bool

    /// Resolved in the app process only; the widget build never reads them.
    @Dependency var starter: RecordingStartCoordinator
    @Dependency var stopper: RecordingControlStopCoordinator

    init() {}

    func perform() async throws -> some IntentResult {
        defer { ControlCenter.shared.reloadAllControls() }
        switch LaunchPolicy.controlAction(turnOn: value, mode: LaunchPolicy.lockedStart) {
        case .stop:
            await stopper.stop()
        case .openAppThenStart:
            do {
                try await continueInForeground(nil, alwaysConfirm: false)
            } catch {
                // Same as the old button: an unlock that is declined does nothing.
                return .result()
            }
            _ = await starter.start(source: .control, foregrounded: true)
        case .startHere:
            var outcome = await starter.start(source: .control, foregrounded: false)
            if outcome == .needsForeground {
                do {
                    try await continueInForeground(nil, alwaysConfirm: false)
                } catch {
                    await starter.foregroundFailed(source: .control)
                    return .result()
                }
                outcome = await starter.start(source: .control, foregrounded: true)
            }
            if let failure = outcome.intentFailure { throw failure }
        }
        return .result()
    }
}
