import Foundation

/// The slice of the recorder a start from outside the app needs; `RecordingStore` conforms.
@MainActor
protocol RecordingControlling: AnyObject {
    var state: RecordingStore.State { get }
    var error: RecordingError? { get }
    func start(source: RecordingSource) async
}

extension LaunchPolicy {
    /// A refused microphone session falls back to the "Tap to start" card; every other error keeps
    /// the store's own `recording_failed`.
    static func fallback(for error: RecordingError) -> Fallback? {
        switch error {
        case .sessionActivation: .showTapToStart(failedReason: "session_activation")
        default: nil
        }
    }
}

/// Decides, starts and falls back for every start that does not come from the app's own button.
@MainActor
final class IntentStartCoordinator {
    typealias Outcome = StartOutcome

    private let recorder: any RecordingControlling
    private let mode: LaunchPolicy.Mode
    private let isLocked: () -> Bool
    private let track: (String, [String: any Sendable]) -> Void
    private let showTapToStart: () async -> Void

    init(
        recorder: any RecordingControlling,
        mode: LaunchPolicy.Mode = LaunchPolicy.lockedStart,
        isLocked: @escaping () -> Bool,
        track: @escaping (String, [String: any Sendable]) -> Void,
        showTapToStart: @escaping () async -> Void
    ) {
        self.recorder = recorder
        self.mode = mode
        self.isLocked = isLocked
        self.track = track
        self.showTapToStart = showTapToStart
    }

    /// `foregrounded` is true once the app is on screen, which settles the locked question.
    func start(source: RecordingSource, foregrounded: Bool = false) async -> Outcome {
        let decision = LaunchPolicy.decide(
            mode: mode,
            isLocked: foregrounded ? false : isLocked(),
            isRecording: recorder.state != .idle
        )
        switch decision {
        case .alreadyRecording: return .ignored
        case .openAppFirst: return .needsForeground
        case .startHere: break
        }

        await recorder.start(source: source)
        if recorder.state != .idle { return .started }
        if let error = recorder.error, case .showTapToStart(let reason)? = LaunchPolicy.fallback(for: error) {
            await fallBack(reason: reason, source: source)
            return .fellBack
        }
        return .failed
    }

    /// The hop to the foreground was refused: never a silent no-op.
    func foregroundFailed(source: RecordingSource) async {
        await fallBack(reason: "session_activation", source: source)
    }

    private func fallBack(reason: String, source: RecordingSource) async {
        await showTapToStart()
        track("recording_failed", RecordingEvents.failed(reason: reason, source: source))
    }
}
