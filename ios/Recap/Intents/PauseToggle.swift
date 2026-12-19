import Foundation

/// What the Pause button does for the recorder's state; pure.
nonisolated enum PauseToggle {
    enum Action: Equatable { case pause, resume, nothing }

    static func action(for state: RecordingStore.State) -> Action {
        switch state {
        case .recording: .pause
        case .paused, .interrupted: .resume
        case .idle, .starting, .finishing: .nothing
        }
    }
}
