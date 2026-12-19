import Foundation
import Testing
@testable import Recap

struct RecordingActivityPresentationTests {
    @Test func interruptedAsksToResume() {
        let state = RecordingActivityAttributes.ContentState(isPaused: true, pausedElapsed: 30, interrupted: true)
        let view = RecordingActivityPresentation(state)
        #expect(view.title == "Paused by a call — tap to resume")
        #expect(view.showsResume)
        #expect(!view.timerRunning)
        #expect(view.compactSymbol == "pause.circle.fill")
    }

    @Test func recordingShowsRunningTimerAndNoResume() {
        let view = RecordingActivityPresentation(RecordingActivityAttributes.ContentState())
        #expect(view.title == "Recording")
        #expect(!view.showsResume)
        #expect(view.timerRunning)
        #expect(view.compactSymbol == "record.circle")
    }

    @Test func pausedByPersonHasNoResumeButton() {
        let view = RecordingActivityPresentation(RecordingActivityAttributes.ContentState(isPaused: true, pausedElapsed: 4))
        #expect(view.title == "Paused")
        #expect(!view.showsResume)
        #expect(!view.timerRunning)
    }

    @Test func oldEncodedStateDecodesAsNotInterrupted() throws {
        let old = Data(#"{"timerReference": 0, "isPaused": true, "pausedElapsed": 12}"#.utf8)
        let state = try JSONDecoder().decode(RecordingActivityAttributes.ContentState.self, from: old)
        #expect(state.interrupted == false)
        #expect(state.isPaused)
        let round = try JSONDecoder().decode(
            RecordingActivityAttributes.ContentState.self,
            from: JSONEncoder().encode(RecordingActivityAttributes.ContentState(interrupted: true))
        )
        #expect(round.interrupted)
    }
}
