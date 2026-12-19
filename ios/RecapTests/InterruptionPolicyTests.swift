import AVFoundation
import Foundation
import Testing
@testable import Recap

struct InterruptionPolicyTests {
    private typealias Policy = InterruptionPolicy

    private func recording(used: Int = 0) -> Policy.State {
        Policy.State(phase: .recording, openGap: nil, autoResumesUsed: used)
    }

    @Test func interruptionWithShouldResumeResumesOnce() {
        var d = Policy.decide(.began, state: recording(), now: 100)
        #expect(d.state.phase == .interrupted)
        #expect(d.action == .none)
        #expect(d.closedGap == nil)
        d = Policy.decide(.ended(shouldResume: true), state: d.state, now: 160)
        #expect(d.action == .resumeSession)
        #expect(d.state.autoResumesUsed == 1)
        #expect(d.closedGap == nil)
        d = Policy.decide(.resumed, state: d.state, now: 161)
        #expect(d.state.phase == .recording)
        #expect(d.action == .none)
        #expect(d.closedGap == MeetingGap(startS: 100, endS: 161, reason: .interruption))
    }

    @Test func interruptionWithoutShouldResumeWaitsForUser() {
        var d = Policy.decide(.began, state: recording(), now: 10)
        d = Policy.decide(.ended(shouldResume: false), state: d.state, now: 20)
        #expect(d.action == .waitForUser)
        #expect(d.state.phase == .interrupted)
        #expect(d.state.openGap?.start == 10)
        #expect(d.state.autoResumesUsed == 0)
        #expect(d.closedGap == nil)
    }

    @Test func secondInterruptionWaitsForUser() {
        var d = Policy.decide(.began, state: recording(used: 1), now: 300)
        d = Policy.decide(.ended(shouldResume: true), state: d.state, now: 330)
        #expect(d.action == .waitForUser)
        #expect(d.state.phase == .interrupted)
        #expect(d.state.autoResumesUsed == 1)
        #expect(d.closedGap == nil)
    }

    @Test func interruptionWhilePausedAddsNoGap() {
        let paused = Policy.State(phase: .paused, openGap: nil, autoResumesUsed: 0)
        var d = Policy.decide(.began, state: paused, now: 50)
        #expect(d.state == paused)
        #expect(d.action == .none)
        #expect(d.closedGap == nil)
        d = Policy.decide(.ended(shouldResume: true), state: d.state, now: 70)
        #expect(d.state == paused)
        #expect(d.action == .none)
        #expect(d.closedGap == nil)
    }

    @Test func routeChangeRestartsWithoutGap() {
        let d = Policy.decide(.routeLost, state: recording(), now: 42)
        #expect(d.action == .resumeSession)
        #expect(d.state.phase == .recording)
        #expect(d.state.openGap == nil)
        #expect(d.closedGap == nil)
        let paused = Policy.State(phase: .paused, openGap: nil, autoResumesUsed: 0)
        #expect(Policy.decide(.routeLost, state: paused, now: 42).action == .none)
    }

    @Test func routeRestartFailureOpensRouteChangeGap() {
        var d = Policy.decide(.routeLost, state: recording(), now: 42)
        d = Policy.decide(.resumeFailed, state: d.state, now: 43)
        #expect(d.state.phase == .interrupted)
        #expect(d.action == .waitForUser)
        #expect(d.state.openGap == Policy.OpenGap(start: 43, reason: .routeChange))
        d = Policy.decide(.userResumed, state: d.state, now: 90)
        #expect(d.closedGap == MeetingGap(startS: 43, endS: 90, reason: .routeChange))
        #expect(d.state.phase == .recording)
    }

    @Test func userResumeClosesGapAtNow() {
        var d = Policy.decide(.began, state: recording(), now: 5)
        d = Policy.decide(.ended(shouldResume: false), state: d.state, now: 8)
        d = Policy.decide(.userResumed, state: d.state, now: 75)
        #expect(d.state.phase == .recording)
        #expect(d.state.openGap == nil)
        #expect(d.action == .none)
        #expect(d.closedGap == MeetingGap(startS: 5, endS: 75, reason: .interruption))
    }

    @Test func stopWhileInterruptedClosesGap() {
        var d = Policy.decide(.began, state: recording(), now: 20)
        d = Policy.decide(.stopped, state: d.state, now: 95)
        #expect(d.state.phase == .finished)
        #expect(d.action == .none)
        #expect(d.closedGap == MeetingGap(startS: 20, endS: 95, reason: .interruption))
    }

    @Test func notificationsMapToEvents() {
        let began = Notification(name: AVAudioSession.interruptionNotification, userInfo: [
            "AVAudioSessionInterruptionTypeKey": UInt(1),
        ])
        #expect(InterruptionEvent(notification: began) == .began)
        let ended = Notification(name: AVAudioSession.interruptionNotification, userInfo: [
            "AVAudioSessionInterruptionTypeKey": UInt(0),
            "AVAudioSessionInterruptionOptionKey": UInt(1),
        ])
        #expect(InterruptionEvent(notification: ended) == .ended(shouldResume: true))
        let lost = Notification(name: AVAudioSession.routeChangeNotification, userInfo: [
            "AVAudioSessionRouteChangeReasonKey": UInt(2),
        ])
        #expect(InterruptionEvent(notification: lost) == .routeLost)
        #expect(InterruptionEvent(notification: Notification(name: .AVAudioEngineConfigurationChange)) == .routeLost)
        let other = Notification(name: AVAudioSession.routeChangeNotification, userInfo: [
            "AVAudioSessionRouteChangeReasonKey": UInt(3),
        ])
        #expect(InterruptionEvent(notification: other) == nil)
    }
}
