import Foundation
import Testing
@testable import Recap

struct RecordToggleTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func state() -> SharedState {
        SharedState(defaults: UserDefaults(suiteName: "recap.toggle.tests.\(UUID().uuidString)")!)
    }

    @Test func readsOffWhenNothingStored() {
        #expect(state().isRecording(now: now) == false)
    }

    @Test func readsOffWhenActiveButNoStart() {
        let s = state()
        s.active = true
        #expect(s.isRecording(now: now) == false)
    }

    @Test func readsOnWhileRecording() {
        let s = state()
        s.active = true
        s.startedAt = now.addingTimeInterval(-3600)
        #expect(s.isRecording(now: now))
    }

    @Test func readsOffWhenFlagIsCleared() {
        let s = state()
        s.active = false
        s.startedAt = now.addingTimeInterval(-60)
        #expect(s.isRecording(now: now) == false)
    }

    @Test func readsOffWhenFlagIsStale() {
        let s = state()
        s.active = true
        s.startedAt = now.addingTimeInterval(-SharedState.staleAfter)
        #expect(s.isRecording(now: now) == false)
        s.startedAt = now.addingTimeInterval(-SharedState.staleAfter + 1)
        #expect(s.isRecording(now: now))
    }

    @Test func toleratesSmallClockStepBack() {
        let s = state()
        s.active = true
        s.startedAt = now.addingTimeInterval(60)
        #expect(s.isRecording(now: now))
        s.startedAt = now.addingTimeInterval(600)
        #expect(s.isRecording(now: now) == false)
    }

    @Test func controlActionTurningOffStops() {
        #expect(LaunchPolicy.controlAction(turnOn: false, mode: .openApp) == .stop)
        #expect(LaunchPolicy.controlAction(turnOn: false, mode: .background) == .stop)
    }

    @Test func controlActionTurningOnFollowsLockedStart() {
        #expect(LaunchPolicy.controlAction(turnOn: true, mode: .openApp) == .openAppThenStart)
        #expect(LaunchPolicy.controlAction(turnOn: true, mode: .background) == .startHere)
    }

    @Test func controlStopBridgeRunsInstalledAction() async {
        let bridge = RecordingControlStopCoordinator()
        let box = Counter()
        bridge.install { await box.bump() }
        await bridge.stop()
        #expect(await box.value == 1)
    }

    @Test func controlStopBridgeWithoutActionIsNoOp() async {
        await RecordingControlStopCoordinator().stop()
    }
}

private actor Counter {
    var value = 0
    func bump() { value += 1 }
}
