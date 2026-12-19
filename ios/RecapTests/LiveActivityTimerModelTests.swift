import Foundation
import Testing
@testable import Recap

struct LiveActivityTimerModelTests {
    private let reference = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func runningCountsFromTheReference() {
        let state = RecordingActivityAttributes.ContentState(timerReference: reference)
        #expect(LiveActivityTimerModel(state) == .running(since: reference))
    }

    @Test func pausedFreezesTheElapsedTime() {
        let state = RecordingActivityAttributes.ContentState(timerReference: reference, isPaused: true, pausedElapsed: 75)
        #expect(LiveActivityTimerModel(state) == .paused(elapsed: 75))
    }

    @Test func waitingAfterACallFreezesToo() {
        let state = RecordingActivityAttributes.ContentState(timerReference: reference, isPaused: true, pausedElapsed: 30, interrupted: true)
        #expect(LiveActivityTimerModel(state) == .waitingAfterCall(elapsed: 30))
    }

    @Test func tapToStartHasNoTimer() {
        let state = RecordingActivityAttributes.ContentState(needsTap: true)
        #expect(LiveActivityTimerModel(state) == .needsTap)
        let view = RecordingActivityPresentation(state)
        #expect(view.title == "Tap to start recording")
        #expect(!view.timerRunning)
    }

    @Test func stateFromThePreviousBuildDecodesWithDefaults() throws {
        let json = #"{"timerReference":0,"isPaused":false,"pausedElapsed":0,"interrupted":false}"#
        let state = try JSONDecoder().decode(RecordingActivityAttributes.ContentState.self, from: Data(json.utf8))
        #expect(!state.needsTap)
        let empty = try JSONDecoder().decode(RecordingActivityAttributes.ContentState.self, from: Data("{}".utf8))
        #expect(!empty.needsTap)
        #expect(!empty.isPaused)
    }

    @Test func needsTapRoundTrips() throws {
        let state = RecordingActivityAttributes.ContentState(needsTap: true)
        let back = try JSONDecoder().decode(RecordingActivityAttributes.ContentState.self, from: JSONEncoder().encode(state))
        #expect(back.needsTap)
    }

    @Test func staleTapToStartCardSaysItExpired() {
        let state = RecordingActivityAttributes.ContentState(needsTap: true)
        #expect(RecordingActivityPresentation(state, isStale: true).title == "Recording didn't start — open the app")
        #expect(RecordingActivityPresentation(state, isStale: false).title == "Tap to start recording")
    }
}
