import Foundation
import Testing
@testable import Recap

struct RecordingScreenModelTests {
    private typealias Model = RecordingScreenModel

    private func model(
        _ state: RecordingStore.State,
        elapsed: TimeInterval = 0,
        error: RecordingError? = nil,
        recovered: Int = 0,
        lowSpace: Bool = false
    ) -> Model {
        Model(state: state, elapsed: elapsed, languageHint: .pl, error: error, recoveredCount: recovered, lowSpaceStopped: lowSpace)
    }

    private func signal(_ state: RecordingStore.State, _ error: RecordingError? = nil) -> Model.Signal {
        Model.Signal(state: state, error: error)
    }

    @Test func aNewRecordingBeginsOnlyFromRest() {
        #expect(Model.startsNewRecording(from: .idle, to: .starting))
        let others: [(RecordingStore.State, RecordingStore.State)] = [
            (.recording, .paused), (.paused, .recording), (.recording, .interrupted),
            (.interrupted, .recording), (.recording, .finishing), (.paused, .finishing),
            (.finishing, .idle), (.starting, .recording), (.starting, .idle), (.starting, .starting)
        ]
        for (old, new) in others {
            #expect(!Model.startsNewRecording(from: old, to: new))
        }
    }

    @Test func theRecordingScreenClosesBetweenRecordings() {
        #expect(!model(.idle).showsRecordingScreen)
        #expect(!model(.starting).showsRecordingScreen)
        for state in [RecordingStore.State.recording, .paused, .interrupted, .finishing] {
            #expect(model(state).showsRecordingScreen)
        }
    }

    @Test func recordingNumberIsCarriedAndDefaultsToZero() {
        #expect(model(.recording).recordingNumber == 0)
        let three = Model(state: .recording, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 0, recordingNumber: 3)
        #expect(three.recordingNumber == 3)
        let one = Model(state: .recording, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 0, recordingNumber: 1)
        let two = Model(state: .recording, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 0, recordingNumber: 2)
        #expect(one != two)
    }

    @Test func idleShowsTheEntryOnly() {
        let idle = model(.idle)
        #expect(idle.phase == .entry)
        #expect(!idle.showsRecordingScreen)
        #expect(idle.banner == nil)
        #expect(model(.starting).phase == .entry)
    }

    @Test func recordingOffersPause() {
        let recording = model(.recording)
        #expect(recording.showsRecordingScreen)
        #expect(recording.primaryControl == .pause)
        #expect(recording.banner == nil)
        #expect(!recording.showsInterruptionBanner)
    }

    @Test func pausedOffersResume() {
        #expect(model(.paused).primaryControl == .resume)
        #expect(model(.paused).banner == nil)
    }

    @Test func interruptedShowsTheCallBannerAndResume() {
        let interrupted = model(.interrupted)
        #expect(interrupted.primaryControl == .resume)
        #expect(interrupted.showsInterruptionBanner)
        #expect(interrupted.banner == .pausedByCall)
        #expect(interrupted.banner?.text == "Paused by a call. Press Resume when you're back in the meeting.")
        // Resume lives in the dock alone: the notice never offers a second one.
        #expect(interrupted.banner?.actionTitle == nil)
    }

    @Test func pausedAndInterruptedSayNothingIsLost() {
        #expect(model(.paused).reassurance == Model.savedLine)
        #expect(model(.interrupted).reassurance == Model.savedLine)
        for state in [RecordingStore.State.idle, .recording, .finishing] {
            #expect(model(state).reassurance == nil)
        }
    }

    @Test func callBannerShowsOnlyWhileACallHasPausedTheMeeting() {
        for state in [RecordingStore.State.idle, .starting, .recording, .paused, .finishing] {
            #expect(!model(state).showsInterruptionBanner)
        }
    }

    @Test func finishingKeepsTheScreenButLocksTheLanguage() {
        let finishing = model(.finishing)
        #expect(finishing.showsRecordingScreen)
        #expect(!finishing.pillEnabled)
        for state in [RecordingStore.State.idle, .starting, .recording, .paused, .interrupted] {
            #expect(model(state).pillEnabled)
        }
    }

    @Test func recoveredMessageFollowsTheCount() {
        #expect(model(.idle, recovered: 1).banner == .recovered)
        #expect(model(.idle, recovered: 0).banner == nil)
        #expect(Model.Banner.recovered.text == "We rescued a recording that was cut off.")
    }

    /// The rescue happened at launch; once a recording has started it is old news and must not return
    /// after that recording stops, even though the launch count is unchanged and the dismissal was cleared.
    @Test func recoveredMessageIsGoneOnceARecordingHasStarted() {
        let after = Model(state: .idle, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 1, recordedSinceLaunch: true)
        #expect(after.banner == nil)
        let lowSpace = Model(state: .idle, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 1, lowSpaceStopped: true, recordedSinceLaunch: true)
        #expect(lowSpace.banner == .lowSpaceStopped)
    }

    @Test func noSpaceMessageNamesTheAmount() {
        let banner = model(.idle, error: .noSpace).banner
        #expect(banner == .noSpace)
        #expect(banner?.text.contains("200 MB") == true)
    }

    @Test func lowSpaceStopMessage() {
        let banner = model(.idle, lowSpace: true).banner
        #expect(banner == .lowSpaceStopped)
        #expect(banner?.text.contains("almost full") == true)
    }

    @Test func microphoneDeniedOffersSettings() {
        let banner = model(.idle, error: .permissionDenied).banner
        #expect(banner == .micDenied)
        #expect(banner?.actionTitle == "Open Settings")
    }

    /// "Try again" would fail every time: the person has to turn Live Activities on first.
    @Test func liveActivitiesOffPointsToSettings() {
        let banner = model(.idle, error: .liveActivityUnavailable).banner
        #expect(banner == .liveActivitiesOff)
        #expect(banner?.actionTitle == "Open Settings")
        #expect(banner?.text.contains("Live Activities") == true)
    }

    /// A Resume refused during a call says so in words; the dock still offers Resume, the notice does not.
    @Test func refusedResumeDuringACallSaysWhy() {
        let banner = model(.interrupted, error: .cannotResumeYet).banner
        #expect(banner == .cannotResumeYet)
        #expect(banner?.text.contains("after the call") == true)
        #expect(banner?.actionTitle == nil)
    }

    @Test func otherStartFailuresSayTryAgain() {
        #expect(model(.idle, error: .sessionActivation).banner == .failed)
        #expect(Model.Banner.failed.text == "Couldn't start recording. Try again.")
    }

    @Test func dismissedMessageIsHiddenAndOthersAreNot() {
        func make(error: RecordingError?, dismissed: Model.Banner?) -> Model {
            Model(state: .idle, elapsed: 0, languageHint: .pl, error: error, recoveredCount: 0, dismissedBanner: dismissed)
        }
        #expect(make(error: .noSpace, dismissed: .noSpace).banner == nil)
        #expect(make(error: .noSpace, dismissed: .recovered).banner == .noSpace)
        #expect(make(error: .noSpace, dismissed: nil).banner == .noSpace)
        let lowSpace = Model(state: .idle, elapsed: 0, languageHint: .pl, error: nil, recoveredCount: 0, lowSpaceStopped: true, dismissedBanner: .lowSpaceStopped)
        #expect(lowSpace.banner == nil)
    }

    @Test func errorOutranksRecoveredMessage() {
        #expect(model(.idle, error: .noSpace, recovered: 2).banner == .noSpace)
    }

    @Test func cuesForEveryTransition() {
        #expect(Model.cue(from: signal(.idle), to: signal(.recording)) == .start)
        #expect(Model.cue(from: signal(.starting), to: signal(.recording)) == .start)
        #expect(Model.cue(from: signal(.recording), to: signal(.paused)) == .pause)
        #expect(Model.cue(from: signal(.paused), to: signal(.recording)) == .resume)
        #expect(Model.cue(from: signal(.interrupted), to: signal(.recording)) == .resume)
        #expect(Model.cue(from: signal(.recording), to: signal(.finishing)) == .stop)
        #expect(Model.cue(from: signal(.paused), to: signal(.finishing)) == .stop)
        #expect(Model.cue(from: signal(.interrupted), to: signal(.finishing)) == .stop)
    }

    @Test func aNewErrorWarns() {
        #expect(Model.cue(from: signal(.starting), to: signal(.idle, .noSpace)) == .warning)
        #expect(Model.cue(from: signal(.interrupted), to: signal(.interrupted, .cannotResumeYet)) == .warning)
    }

    @Test func unchangedOrUnrelatedChangesGiveNoCue() {
        #expect(Model.cue(from: signal(.recording), to: signal(.recording)) == nil)
        #expect(Model.cue(from: signal(.idle, .noSpace), to: signal(.idle, .noSpace)) == nil)
        #expect(Model.cue(from: signal(.finishing), to: signal(.idle)) == nil)
        #expect(Model.cue(from: signal(.idle), to: signal(.starting)) == nil)
        // Time passing is not part of the signal at all.
        #expect(model(.recording, elapsed: 1) != model(.recording, elapsed: 2))
        #expect(Model.Signal(state: .recording, error: nil) == Model.Signal(state: .recording, error: nil))
    }

    @Test func reduceMotionSwapsTheMovementForAFade() {
        #expect(Model.transition(reduceMotion: true) == .crossFade)
        #expect(Model.transition(reduceMotion: false) == .matchedGeometry)
    }

    @Test func timerIsSpokenInWords() {
        let short = model(.recording, elapsed: 59).timerAccessibilityLabel
        #expect(short.hasPrefix("Recording time"))
        #expect(short.contains("59 seconds"))
        let ten = model(.recording, elapsed: 605).timerAccessibilityLabel
        #expect(ten.contains("10 minutes"))
        #expect(ten.contains("5 seconds"))
        let hour = model(.recording, elapsed: 3605).timerAccessibilityLabel
        #expect(hour.contains("1 hour"))
    }
}
