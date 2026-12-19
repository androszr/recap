import Foundation
import Testing
@testable import Recap

struct LaunchPolicyTests {
    @Test func lockedStartDefaultsToOpeningTheApp() {
        #expect(LaunchPolicy.lockedStart == .openApp)
    }

    @Test func openAppModeAndLockedOpensTheAppFirst() {
        #expect(LaunchPolicy.decide(mode: .openApp, isLocked: true, isRecording: false) == .openAppFirst)
    }

    @Test func openAppModeAndUnlockedStartsHere() {
        #expect(LaunchPolicy.decide(mode: .openApp, isLocked: false, isRecording: false) == .startHere)
    }

    @Test func backgroundModeStartsHereEvenWhenLocked() {
        #expect(LaunchPolicy.decide(mode: .background, isLocked: true, isRecording: false) == .startHere)
    }

    @Test func alreadyRecordingIsIgnoredInEveryMode() {
        #expect(LaunchPolicy.decide(mode: .openApp, isLocked: true, isRecording: true) == .alreadyRecording)
        #expect(LaunchPolicy.decide(mode: .background, isLocked: false, isRecording: true) == .alreadyRecording)
    }

    @Test func sessionActivationFallsBackToTapToStart() {
        #expect(LaunchPolicy.fallback(for: .sessionActivation) == .showTapToStart(failedReason: "session_activation"))
    }

    @Test func otherErrorsHaveNoFallback() {
        #expect(LaunchPolicy.fallback(for: .noSpace) == nil)
        #expect(LaunchPolicy.fallback(for: .permissionDenied) == nil)
        #expect(LaunchPolicy.fallback(for: .engineError) == nil)
    }

    @Test func pauseToggleFollowsTheRecorderState() {
        #expect(PauseToggle.action(for: .recording) == .pause)
        #expect(PauseToggle.action(for: .paused) == .resume)
        #expect(PauseToggle.action(for: .interrupted) == .resume)
        #expect(PauseToggle.action(for: .idle) == .nothing)
        #expect(PauseToggle.action(for: .starting) == .nothing)
        #expect(PauseToggle.action(for: .finishing) == .nothing)
    }
}
