import Foundation

/// What the Lock Screen card and the Dynamic Island show for one `ContentState`; pure, so a test can read it.
nonisolated struct RecordingActivityPresentation: Equatable, Sendable {
    let title: String
    let timerRunning: Bool
    let showsResume: Bool
    let compactSymbol: String

    init(_ state: RecordingActivityAttributes.ContentState) {
        if state.interrupted {
            title = "Paused by a call — tap to resume"
        } else {
            title = state.isPaused ? "Paused" : "Recording"
        }
        timerRunning = !state.isPaused && !state.interrupted
        showsResume = state.interrupted
        compactSymbol = (state.isPaused || state.interrupted) ? "pause.circle.fill" : "record.circle"
    }
}
