import Foundation

/// What the Lock Screen card and the Dynamic Island show for one `ContentState`; pure, so a test can read it.
nonisolated struct RecordingActivityPresentation: Equatable, Sendable {
    let title: String
    let timerRunning: Bool
    let showsResume: Bool
    let compactSymbol: String

    /// `isStale` is only read for the "Tap to start" card, which expires after five minutes.
    init(_ state: RecordingActivityAttributes.ContentState, isStale: Bool = false) {
        if state.needsTap {
            title = isStale ? "Recording didn't start — open the app" : "Tap to start recording"
        } else if state.interrupted {
            title = "Paused by a call — tap to resume"
        } else {
            title = state.isPaused ? "Paused" : "Recording"
        }
        timerRunning = !state.isPaused && !state.interrupted && !state.needsTap
        showsResume = state.interrupted
        compactSymbol = state.needsTap ? "record.circle" : (state.isPaused || state.interrupted) ? "pause.circle.fill" : "record.circle"
    }
}
