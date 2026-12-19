import Foundation

/// The one rule for a start from outside the app: record right here, or open the app first.
/// Compiled into the widget extension too (the Control Center button reads `lockedStart`).
nonisolated enum LaunchPolicy {
    enum Mode: Sendable { case background, openApp }

    /// What a start from a locked phone does. `.openApp` until the device spike's `Locked start`
    /// row says PASS; then this one line becomes `.background`.
    static let lockedStart: Mode = .openApp

    /// The intent behind the Control Center button, which must match `lockedStart`: `OpenAndRecordIntent`
    /// for `.openApp`, `StartRecordingIntent` for `.background`. A control cannot pick at run time, so
    /// flip both lines together.
    typealias ControlIntent = OpenAndRecordIntent

    enum Decision: Equatable, Sendable { case startHere, openAppFirst, alreadyRecording }

    static func decide(mode: Mode, isLocked: Bool, isRecording: Bool) -> Decision {
        if isRecording { return .alreadyRecording }
        if isLocked && mode == .openApp { return .openAppFirst }
        return .startHere
    }

    enum Fallback: Equatable, Sendable {
        case showTapToStart(failedReason: String)
    }
}
