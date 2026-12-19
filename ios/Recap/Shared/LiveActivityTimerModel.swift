import Foundation

/// What the Live Activity's clock does for one `ContentState`; pure, so a test can read it.
nonisolated enum LiveActivityTimerModel: Equatable, Sendable {
    case running(since: Date)
    case paused(elapsed: TimeInterval)
    case waitingAfterCall(elapsed: TimeInterval)
    case needsTap

    init(_ state: RecordingActivityAttributes.ContentState) {
        if state.needsTap {
            self = .needsTap
        } else if state.interrupted {
            self = .waitingAfterCall(elapsed: state.pausedElapsed)
        } else if state.isPaused {
            self = .paused(elapsed: state.pausedElapsed)
        } else {
            self = .running(since: state.timerReference)
        }
    }
}
