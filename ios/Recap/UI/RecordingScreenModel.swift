import Foundation

/// What the record entry and the recording screen show, decided from plain values so tests need no store.
/// The views only arrange what this says.
struct RecordingScreenModel: Equatable, Sendable {
    enum Phase: Equatable, Sendable { case entry, recording, paused, interrupted, finishing }
    enum Control: Equatable, Sendable { case pause, resume }
    enum TransitionStyle: Equatable, Sendable { case matchedGeometry, crossFade }
    enum HapticCue: Equatable, Sendable { case start, pause, resume, stop, warning }

    enum Banner: Equatable, Sendable {
        case pausedByCall, cannotResumeYet, recovered, noSpace, lowSpaceStopped, micDenied, liveActivitiesOff, failed

        var text: String {
            switch self {
            case .pausedByCall: "Paused by a call. Press Resume when you're back in the meeting."
            case .cannotResumeYet: RecordingError.cannotResumeYet.message
            case .recovered: "We rescued a recording that was cut off."
            case .noSpace: "Not enough free space to record — free up at least 200 MB."
            case .lowSpaceStopped: "Stopped early: your iPhone is almost full. The meeting was saved."
            case .micDenied: "Bob Recap can't use the microphone."
            case .liveActivitiesOff: RecordingError.liveActivityUnavailable.message
            case .failed: "Couldn't start recording. Try again."
            }
        }

        /// The button beside the message, if it has one. A call's notice has none: Resume is in the dock,
        /// once, never a second time beside the words.
        var actionTitle: String? {
            switch self {
            case .micDenied, .liveActivitiesOff: "Open Settings"
            default: nil
            }
        }

        var isWarning: Bool {
            switch self {
            case .recovered, .pausedByCall: false
            default: true
            }
        }
    }

    /// The part of the store that can earn a tap: its state and whether an error is showing.
    /// Never the elapsed time or the level, which change many times a second.
    struct Signal: Equatable, Sendable {
        var state: RecordingStore.State
        var error: RecordingError?
    }

    static let consentLine = "Let people know you're recording"
    static let savedLine = "Nothing is lost — everything so far is saved"

    let state: RecordingStore.State
    let elapsed: TimeInterval
    let languageHint: LanguageHint
    let error: RecordingError?
    let recoveredCount: Int
    let lowSpaceStopped: Bool
    /// True once a recording has started since launch: the launch-time rescue message is news only until then.
    let recordedSinceLaunch: Bool
    /// A message the person dismissed; held in memory by the screen and never stored.
    let dismissedBanner: Banner?
    /// Which recording since launch; the live waveform is keyed by it so a new recording always starts empty.
    let recordingNumber: Int

    /// The one moment a new recording begins: the store only enters `.starting` from `.idle`.
    static func startsNewRecording(from old: RecordingStore.State, to new: RecordingStore.State) -> Bool {
        new == .starting && old != .starting
    }

    init(
        state: RecordingStore.State,
        elapsed: TimeInterval,
        languageHint: LanguageHint,
        error: RecordingError?,
        recoveredCount: Int,
        lowSpaceStopped: Bool = false,
        recordedSinceLaunch: Bool = false,
        dismissedBanner: Banner? = nil,
        recordingNumber: Int = 0
    ) {
        self.state = state
        self.elapsed = elapsed
        self.languageHint = languageHint
        self.error = error
        self.recoveredCount = recoveredCount
        self.lowSpaceStopped = lowSpaceStopped
        self.recordedSinceLaunch = recordedSinceLaunch
        self.dismissedBanner = dismissedBanner
        self.recordingNumber = recordingNumber
    }

    var phase: Phase {
        switch state {
        case .idle, .starting: .entry
        case .recording: .recording
        case .paused: .paused
        case .interrupted: .interrupted
        case .finishing: .finishing
        }
    }

    var showsRecordingScreen: Bool { phase != .entry }

    /// Pause while recording, Resume once paused or interrupted.
    var primaryControl: Control {
        switch phase {
        case .paused, .interrupted: .resume
        default: .pause
        }
    }

    var showsInterruptionBanner: Bool { phase == .interrupted }

    /// Under the timer while paused or interrupted, so a stop in the middle never feels like a loss.
    var reassurance: String? { primaryControl == .resume && phase != .finishing ? Self.savedLine : nil }

    /// The language can be changed until Stop.
    var pillEnabled: Bool { phase != .finishing }

    var banner: Banner? {
        guard let shown = shownBanner, shown != dismissedBanner else { return nil }
        return shown
    }

    private var shownBanner: Banner? {
        switch phase {
        case .interrupted:
            // A refused Resume says why in words, not only with a warning tap.
            return error == .cannotResumeYet ? .cannotResumeYet : .pausedByCall
        case .recording, .paused, .finishing:
            return nil
        case .entry:
            if let error {
                switch error {
                case .noSpace: return .noSpace
                case .permissionDenied: return .micDenied
                case .liveActivityUnavailable: return .liveActivitiesOff
                default: return .failed
                }
            }
            if lowSpaceStopped { return .lowSpaceStopped }
            if recoveredCount > 0 && !recordedSinceLaunch { return .recovered }
            return nil
        }
    }

    var timerAccessibilityLabel: String {
        "Recording time, \(DurationFormat.spoken(seconds: Int(max(elapsed, 0))))"
    }

    /// Which tap the phone gives for a change; nil for everything else.
    static func cue(from old: Signal, to new: Signal) -> HapticCue? {
        if let error = new.error, error != old.error { return .warning }
        switch (old.state, new.state) {
        case (.idle, .recording), (.starting, .recording): return .start
        case (.recording, .paused): return .pause
        case (.paused, .recording), (.interrupted, .recording): return .resume
        case (.recording, .finishing), (.paused, .finishing), (.interrupted, .finishing): return .stop
        default: return nil
        }
    }

    /// A cross-fade replaces the growing movement when the person asked for less motion.
    static func transition(reduceMotion: Bool) -> TransitionStyle {
        reduceMotion ? .crossFade : .matchedGeometry
    }
}
