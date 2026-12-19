import Foundation
import Testing
@testable import Recap

@MainActor
private final class FakeRecorder: RecordingControlling {
    var state: RecordingStore.State = .idle
    var error: RecordingError?
    var failWith: RecordingError?
    private(set) var startedSources: [RecordingSource] = []

    func start(source: RecordingSource) async {
        startedSources.append(source)
        if let failWith {
            error = failWith
            state = .idle
        } else {
            state = .recording
        }
    }
}

@MainActor
private final class Rig {
    let recorder = FakeRecorder()
    var locked = false
    var tapCards = 0
    var events: [(name: String, properties: [String: any Sendable])] = []

    func coordinator(mode: LaunchPolicy.Mode = .openApp) -> IntentStartCoordinator {
        IntentStartCoordinator(
            recorder: recorder,
            mode: mode,
            isLocked: { [unowned self] in self.locked },
            track: { [unowned self] name, props in self.events.append((name, props)) },
            showTapToStart: { [unowned self] in self.tapCards += 1 }
        )
    }
}

@MainActor
struct IntentStartCoordinatorTests {
    @Test func lockedInOpenAppModeNeedsForegroundAndTouchesNothing() async {
        let rig = Rig()
        rig.locked = true
        let outcome = await rig.coordinator().start(source: .shortcut)
        #expect(outcome == .needsForeground)
        #expect(rig.recorder.startedSources.isEmpty)
        #expect(rig.events.isEmpty)
    }

    @Test func unlockedStartsWithTheGivenSource() async {
        let rig = Rig()
        let outcome = await rig.coordinator().start(source: .control)
        #expect(outcome == .started)
        #expect(rig.recorder.startedSources == [.control])
    }

    @Test func lockedInBackgroundModeStartsHere() async {
        let rig = Rig()
        rig.locked = true
        let outcome = await rig.coordinator(mode: .background).start(source: .shortcut)
        #expect(outcome == .started)
    }

    @Test func foregroundedStartIgnoresTheLockProbe() async {
        let rig = Rig()
        rig.locked = true
        let outcome = await rig.coordinator().start(source: .control, foregrounded: true)
        #expect(outcome == .started)
        #expect(rig.recorder.startedSources == [.control])
    }

    @Test func alreadyRecordingIsIgnoredWithNoEvent() async {
        let rig = Rig()
        rig.recorder.state = .recording
        let outcome = await rig.coordinator().start(source: .shortcut)
        #expect(outcome == .ignored)
        #expect(rig.recorder.startedSources.isEmpty)
        #expect(rig.events.isEmpty)
        #expect(rig.tapCards == 0)
    }

    @Test func sessionActivationShowsTapToStartAndCountsTheFailure() async {
        let rig = Rig()
        rig.recorder.failWith = .sessionActivation
        let outcome = await rig.coordinator().start(source: .liveActivity)
        #expect(outcome == .fellBack)
        #expect(rig.tapCards == 1)
        #expect(rig.events.count == 1)
        #expect(rig.events.first?.name == "recording_failed")
        #expect(rig.events.first?.properties["reason"] as? String == "session_activation")
        #expect(rig.events.first?.properties["source"] as? String == "live_activity")
    }

    @Test func noSpaceShowsNoTapToStartAndSendsNothingItself() async {
        let rig = Rig()
        rig.recorder.failWith = .noSpace
        let outcome = await rig.coordinator().start(source: .shortcut)
        #expect(outcome == .failed)
        #expect(rig.tapCards == 0)
        #expect(rig.events.isEmpty)
    }

    @Test func aFailedForegroundHopShowsTapToStart() async {
        let rig = Rig()
        rig.locked = true
        await rig.coordinator().foregroundFailed(source: .control)
        #expect(rig.tapCards == 1)
        #expect(rig.events.first?.properties["reason"] as? String == "session_activation")
        #expect(rig.events.first?.properties["source"] as? String == "control")
    }
}

struct StartOutcomeTests {
    @Test func onlyAFailedStartIsReportedBackToSiri() {
        #expect(StartOutcome.failed.intentFailure != nil)
        for quiet in [StartOutcome.started, .needsForeground, .ignored, .fellBack] {
            #expect(quiet.intentFailure == nil)
        }
    }
}
