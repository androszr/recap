import Foundation
import Testing
@testable import Recap

@MainActor
private final class FakePlayer: AudioPlaying {
    var duration: TimeInterval
    var currentTime: TimeInterval = 0
    var isPlaying = false
    var rate: Float = 1
    private(set) var seeks: [TimeInterval] = []

    init(duration: TimeInterval) { self.duration = duration }

    func play() { isPlaying = true }
    func pause() { isPlaying = false }
    func seek(to time: TimeInterval) { seeks.append(time); currentTime = time }
}

@MainActor
struct PlayerModelTests {
    private func make(duration: TimeInterval = 100) -> (PlayerModel, FakePlayer) {
        let fake = FakePlayer(duration: duration)
        return (PlayerModel(player: fake), fake)
    }

    @Test func skippingForwardStopsAtTheEnd() {
        let (model, fake) = make()
        fake.currentTime = 95
        model.skip(by: 15)
        #expect(fake.currentTime == 100)
        #expect(model.currentTime == 100)
    }

    @Test func skippingBackStopsAtTheStart() {
        let (model, fake) = make()
        fake.currentTime = 5
        model.skip(by: -15)
        #expect(fake.currentTime == 0)
    }

    @Test func speedCyclesAndTheRateFollows() {
        let (model, fake) = make()
        #expect(model.speed == .x1)
        model.cycleSpeed(); #expect(model.speed == .x1_5); #expect(fake.rate == 1.5)
        model.cycleSpeed(); #expect(model.speed == .x2); #expect(fake.rate == 2.0)
        model.cycleSpeed(); #expect(model.speed == .x1); #expect(fake.rate == 1.0)
    }

    @Test func toggleStartsAndPauses() {
        let (model, fake) = make()
        model.toggle()
        #expect(model.isPlaying && fake.isPlaying)
        model.toggle()
        #expect(!model.isPlaying && !fake.isPlaying)
    }

    @Test func playingKeepsTheChosenSpeed() {
        let (model, fake) = make()
        model.cycleSpeed()
        model.toggle()
        #expect(fake.rate == 1.5)
    }

    @Test func aBlockedPlayerDoesNotPlay() {
        let (model, fake) = make()
        model.isBlocked = true
        model.toggle()
        #expect(!model.isPlaying && !fake.isPlaying)
    }

    @Test func blockingWhilePlayingPauses() {
        let (model, fake) = make()
        model.toggle()
        model.isBlocked = true
        #expect(!model.isPlaying && !fake.isPlaying)
    }

    @Test func tickingDuringAScrubDoesNotMoveTheThumb() {
        let (model, fake) = make()
        model.toggle()
        model.beginScrub()
        model.scrub(to: 40)
        fake.currentTime = 12
        model.tick()
        #expect(model.displayTime == 40)
        #expect(model.currentTime == 0)
    }

    @Test func endingAScrubSeeksExactlyOnce() {
        let (model, fake) = make()
        model.beginScrub()
        model.scrub(to: 10)
        model.scrub(to: 55)
        #expect(fake.seeks.isEmpty)
        model.endScrub()
        model.endScrub()
        #expect(fake.seeks == [55])
        #expect(model.currentTime == 55)
        #expect(!model.isScrubbing)
    }

    @Test func scrubbingStaysInsideTheAudio() {
        let (model, _) = make()
        model.beginScrub()
        model.scrub(to: 500)
        #expect(model.scrubTime == 100)
        model.scrub(to: -3)
        #expect(model.scrubTime == 0)
    }

    @Test func reachingTheEndPausesAtTheStart() {
        let (model, fake) = make()
        model.toggle()
        fake.currentTime = 100
        fake.isPlaying = false
        model.tick()
        #expect(!model.isPlaying)
        #expect(model.currentTime == 0)
        #expect(fake.currentTime == 0)
    }

    @Test func anInterruptionMidFileKeepsThePosition() {
        let (model, fake) = make()
        model.toggle()
        fake.currentTime = 40
        fake.isPlaying = false
        model.tick()
        #expect(!model.isPlaying)
        #expect(model.currentTime == 40)
        #expect(fake.seeks.isEmpty)
    }

    @Test func tickingFollowsThePlayer() {
        let (model, fake) = make()
        model.toggle()
        fake.currentTime = 7
        model.tick()
        #expect(model.currentTime == 7)
    }

    @Test func zeroLengthAudioDisablesTheControls() {
        let (model, fake) = make(duration: 0)
        #expect(!model.isEnabled && !model.canPlay)
        model.toggle()
        model.skip(by: 15)
        model.beginScrub()
        model.endScrub()
        model.tick()
        #expect(!model.isPlaying && !fake.isPlaying)
        #expect(fake.seeks.isEmpty)
    }

    @Test func noPlayerAtAllDoesNotCrash() {
        let model = PlayerModel()
        model.toggle()
        model.skip(by: 15)
        model.cycleSpeed()
        model.tick()
        #expect(!model.isEnabled)
    }

    @Test func aRecordingStartPausesPlaybackWithoutTheScreen() {
        let center = NotificationCenter()
        let fake = FakePlayer(duration: 100)
        let model = PlayerModel(player: fake, notificationCenter: center)
        model.toggle()
        #expect(model.isPlaying && fake.isPlaying)
        center.post(name: .recordingWillStart, object: nil)
        #expect(!model.isPlaying)
        #expect(!fake.isPlaying)
    }
}
