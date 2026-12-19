import SwiftUI

enum HapticEvent: CaseIterable {
    case recordStart, recordStop, pause, resume, selection, warning

    var feedback: SensoryFeedback {
        switch self {
        case .recordStart: .start
        case .recordStop: .stop
        case .pause, .resume: .impact(weight: .light)
        case .selection: .selection
        case .warning: .warning
        }
    }
}

extension View {
    /// Fires the event's feedback when `trigger` changes. Trigger on modes and choices, never on levels or time.
    func haptic<T: Equatable>(_ event: HapticEvent, trigger: T) -> some View {
        sensoryFeedback(event.feedback, trigger: trigger)
    }
}
