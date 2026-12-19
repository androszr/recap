import ActivityKit
import Foundation

/// The Live Activity's shape, compiled into the app and the widget extension.
nonisolated struct RecordingActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// The moment the timer would have read zero; `now - elapsed`.
        var timerReference: Date
        var isPaused: Bool
        var pausedElapsed: TimeInterval

        init(timerReference: Date = Date(), isPaused: Bool = false, pausedElapsed: TimeInterval = 0) {
            self.timerReference = timerReference
            self.isPaused = isPaused
            self.pausedElapsed = pausedElapsed
        }

        private enum Keys: String, CodingKey { case timerReference, isPaused, pausedElapsed }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            timerReference = try c.decodeIfPresent(Date.self, forKey: .timerReference) ?? Date()
            isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
            pausedElapsed = try c.decodeIfPresent(TimeInterval.self, forKey: .pausedElapsed) ?? 0
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(timerReference, forKey: .timerReference)
            try c.encode(isPaused, forKey: .isPaused)
            try c.encode(pausedElapsed, forKey: .pausedElapsed)
        }
    }

    var meetingID: String
}
