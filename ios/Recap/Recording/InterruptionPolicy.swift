import AVFoundation
import Foundation

/// What happened to the recording that the recorder did not ask for.
nonisolated enum InterruptionEvent: Equatable, Sendable {
    case began
    case ended(shouldResume: Bool)
    /// The microphone the recording was using went away (headset or Bluetooth lost).
    case routeLost
    /// Capture was restarted on its own after the phone said it could.
    case resumed
    /// Capture could not be restarted.
    case resumeFailed
    /// The person pressed Resume and capture is running again.
    case userResumed
    case stopped

    /// Reads the two `AVAudioSession` notifications; anything else is not an event.
    init?(notification: Notification) {
        let info = notification.userInfo
        switch notification.name {
        case AVAudioSession.interruptionNotification:
            guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return nil }
            switch type {
            case .began:
                self = .began
            case .ended:
                let options = (info?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
                self = .ended(shouldResume: options.contains(.shouldResume))
            @unknown default:
                return nil
            }
        case .AVAudioEngineConfigurationChange:
            // The engine stopped itself (the input changed format, for example when AirPods connect); same remedy as a lost input.
            self = .routeLost
        case AVAudioSession.routeChangeNotification:
            guard let raw = info?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return nil }
            self = .routeLost
        default:
            return nil
        }
    }
}

/// The one fixed rule for interruptions: resume on its own once per recording, then ask. Pure; times are
/// wall-clock seconds since the recording started.
nonisolated enum InterruptionPolicy {
    enum Phase: Equatable, Sendable { case recording, paused, interrupted, finished }

    struct OpenGap: Equatable, Sendable {
        var start: TimeInterval
        var reason: GapReason
    }

    struct State: Equatable, Sendable {
        var phase: Phase
        var openGap: OpenGap?
        var autoResumesUsed: Int

        static let recording = State(phase: .recording, openGap: nil, autoResumesUsed: 0)
    }

    enum Action: Equatable, Sendable { case resumeSession, waitForUser, none }

    struct Decision: Equatable, Sendable {
        var state: State
        var closedGap: MeetingGap?
        var action: Action
    }

    static func decide(_ event: InterruptionEvent, state: State, now: TimeInterval) -> Decision {
        var next = state
        switch (event, state.phase) {
        case (.began, .recording):
            next.phase = .interrupted
            next.openGap = OpenGap(start: now, reason: .interruption)
            return Decision(state: next, closedGap: nil, action: .none)

        case (.ended(let shouldResume), .interrupted):
            if shouldResume, state.autoResumesUsed == 0 {
                next.autoResumesUsed = 1
                return Decision(state: next, closedGap: nil, action: .resumeSession)
            }
            return Decision(state: next, closedGap: nil, action: .waitForUser)

        case (.routeLost, .recording):
            return Decision(state: next, closedGap: nil, action: .resumeSession)

        case (.resumed, .interrupted), (.userResumed, .interrupted):
            next.phase = .recording
            next.openGap = nil
            return Decision(state: next, closedGap: close(state.openGap, at: now), action: .none)

        case (.resumeFailed, .recording):
            next.phase = .interrupted
            next.openGap = OpenGap(start: now, reason: .routeChange)
            return Decision(state: next, closedGap: nil, action: .waitForUser)

        case (.resumeFailed, .interrupted):
            return Decision(state: next, closedGap: nil, action: .waitForUser)

        case (.stopped, .interrupted):
            next.phase = .finished
            next.openGap = nil
            return Decision(state: next, closedGap: close(state.openGap, at: now), action: .none)

        case (.stopped, _):
            next.phase = .finished
            return Decision(state: next, closedGap: nil, action: .none)

        default:
            // Paused: nothing is being recorded, so a call or a lost headset costs nothing.
            return Decision(state: next, closedGap: nil, action: .none)
        }
    }

    private static func close(_ gap: OpenGap?, at now: TimeInterval) -> MeetingGap? {
        gap.map { MeetingGap(startS: $0.start, endS: max(now, $0.start), reason: $0.reason) }
    }
}
