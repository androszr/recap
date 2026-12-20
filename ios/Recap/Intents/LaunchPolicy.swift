import Foundation

/// The one rule for a start from outside the app: record right here, or open the app first.
/// Compiled into the widget extension too (the Control Center switch reads `lockedStart`).
nonisolated enum LaunchPolicy {
    enum Mode: Sendable { case background, openApp }

    /// What a start from a locked phone does. `.openApp` until the device spike's `Locked start`
    /// row says PASS; then this one line becomes `.background`.
    static let lockedStart: Mode = .openApp

    enum ControlAction: Equatable, Sendable { case stop, openAppThenStart, startHere }

    /// What a tap on the Control Center switch does. Turning it off always stops; turning it on
    /// follows `mode` (the control reads `lockedStart` at run time, so there is nothing to flip in pairs).
    static func controlAction(turnOn: Bool, mode: Mode) -> ControlAction {
        guard turnOn else { return .stop }
        return mode == .openApp ? .openAppThenStart : .startHere
    }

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
