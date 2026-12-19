import ActivityKit
import Foundation

/// The Live Activity's shape, compiled into the app and the widget extension.
nonisolated struct RecordingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// The moment the timer would have read zero; `now - elapsed`.
        var timerReference: Date
        var isPaused: Bool
        var pausedElapsed: TimeInterval
        /// Waiting for the person after a call, Siri or an alarm; the timer is frozen too.
        var interrupted: Bool
        /// "Tap to start": a start from outside the app could not begin; no recording is running.
        var needsTap: Bool

        init(timerReference: Date = Date(), isPaused: Bool = false, pausedElapsed: TimeInterval = 0, interrupted: Bool = false, needsTap: Bool = false) {
            self.timerReference = timerReference
            self.isPaused = isPaused
            self.pausedElapsed = pausedElapsed
            self.interrupted = interrupted
            self.needsTap = needsTap
        }

        private enum Keys: String, CodingKey { case timerReference, isPaused, pausedElapsed, interrupted, needsTap }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            timerReference = try c.decodeIfPresent(Date.self, forKey: .timerReference) ?? Date()
            isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
            pausedElapsed = try c.decodeIfPresent(TimeInterval.self, forKey: .pausedElapsed) ?? 0
            interrupted = try c.decodeIfPresent(Bool.self, forKey: .interrupted) ?? false
            needsTap = try c.decodeIfPresent(Bool.self, forKey: .needsTap) ?? false
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(timerReference, forKey: .timerReference)
            try c.encode(isPaused, forKey: .isPaused)
            try c.encode(pausedElapsed, forKey: .pausedElapsed)
            try c.encode(interrupted, forKey: .interrupted)
            try c.encode(needsTap, forKey: .needsTap)
        }
    }

    var meetingID: String
}
