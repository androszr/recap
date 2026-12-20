import AVFoundation
import Foundation
import Testing
@testable import Recap

@MainActor
private final class Harness {
    let root = FileManager.default.temporaryDirectory.appending(path: "recap-store-\(UUID().uuidString)", directoryHint: .isDirectory)
    let capture = FakeAudioCapture()
    let session = FakeAudioSession()
    let activity = FakeLiveActivity()
    let clock = FakeClock()
    let log = EventLog()
    let center = NotificationCenter()
    let shared: SharedState
    let defaults: UserDefaults
    var freeBytes: Int64 = 500_000_000
    var permission = true
    var tapCardEnds = 0
    var reloads = 0
    var store: RecordingStore!

    var meetingsRoot: URL { root.appending(path: "Meetings", directoryHint: .isDirectory) }
    var inProgressRoot: URL { root.appending(path: "InProgress", directoryHint: .isDirectory) }

    init() {
        let suite = "recap.store.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        shared = SharedState(defaults: defaults)
        store = RecordingStore(
            capture: capture,
            audioSession: session,
            liveActivity: activity,
            clock: clock,
            freeBytes: { [unowned self] in self.freeBytes },
            micPermission: { [unowned self] in self.permission },
            inProgressRoot: inProgressRoot,
            writer: MeetingFolderWriter(root: meetingsRoot),
            shared: shared,
            defaults: defaults,
            languageHint: .pl,
            notificationCenter: center,
            endTapCard: { [unowned self] in self.tapCardEnds += 1 },
            track: { [log] name, properties in log.events.append((name, properties)) },
            reloadControls: { [unowned self] in self.reloads += 1 }
        )
    }

    func meetingFolders() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: meetingsRoot, includingPropertiesForKeys: nil)) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") }
    }

    func inProgressFolders() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: inProgressRoot, includingPropertiesForKeys: nil)) ?? []
    }

    func meta(of folder: URL) throws -> MeetingMeta {
        try JSONDecoder().decode(MeetingMeta.self, from: Data(contentsOf: folder.appending(path: "meta.json")))
    }

    func run(_ seconds: Int) {
        capture.emit(seconds: seconds)
        clock.advance(TimeInterval(seconds))
    }

    func interruptionBegan() {
        center.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
            AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue,
        ])
    }

    func interruptionEnded(shouldResume: Bool) {
        center.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
            AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue,
            AVAudioSessionInterruptionOptionKey: shouldResume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0,
        ])
    }

    func engineConfigurationChanged() {
        center.post(name: .AVAudioEngineConfigurationChange, object: nil)
    }

    func headsetLost() {
        center.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [
            AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue,
        ])
    }

    deinit { try? FileManager.default.removeItem(at: root) }
}

@MainActor
struct RecordingStoreTests {
    @Test func recordPauseResumeStopWritesMeeting() async throws {
        let h = Harness()
        await h.store.start()
        #expect(h.store.state == .recording)
        h.run(40)
        await h.store.pause()
        #expect(h.store.state == .paused)
        h.clock.advance(20)
        await h.store.resume()
        h.run(10)
        await h.store.stop(reason: .user)

        #expect(h.store.state == .idle)
        let folders = h.meetingFolders()
        #expect(folders.count == 1)
        let folder = try #require(folders.first)
        for name in ["audio.m4a", "meta.json", "DONE.json"] {
            #expect(FileManager.default.fileExists(atPath: folder.appending(path: name).path))
        }
        let meta = try h.meta(of: folder)
        #expect(abs(meta.durationS - 50) <= 1)
        #expect(meta.languageHint == .pl)
        #expect(meta.gaps.isEmpty)
        #expect(h.inProgressFolders().isEmpty)
        #expect(h.log.last("recording_stopped")?["reason"] as? String == "user")
    }

    @Test func languageHintChosenBeforeStopLandsInMeeting() async throws {
        let h = Harness()
        await h.store.start(languageHint: .pl)
        h.run(5)
        await h.store.pause()
        h.store.setLanguageHint(.mixed)
        await h.store.stop(reason: .user)
        let folder = try #require(h.meetingFolders().first)
        #expect(try h.meta(of: folder).languageHint == .mixed)
    }

    @Test func anAcceptedStartAnnouncesItselfBeforeTheSessionTurns() async {
        let h = Harness()
        var activationsAtPost: [Int] = []
        let session = h.session
        let token = h.center.addObserver(forName: .recordingWillStart, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { activationsAtPost.append(session.activateCount) }
        }
        defer { h.center.removeObserver(token) }
        await h.store.start()
        #expect(activationsAtPost == [0])
        await h.store.start()  // already recording: ignored, no second announcement
        #expect(activationsAtPost == [0])
    }

    @Test func anyStartEndsTheTapToStartCard() async {
        let h = Harness()
        await h.store.start()
        #expect(h.store.state == .recording)
        #expect(h.tapCardEnds == 1)
    }

    @Test func aRefusedStartLeavesTheTapToStartCard() async {
        let h = Harness()
        h.permission = false
        await h.store.start()
        #expect(h.tapCardEnds == 0)
    }

    @Test func doubleStartIgnored() async {
        let h = Harness()
        await h.store.start()
        await h.store.start()
        #expect(h.capture.startCount == 1)
        #expect(h.activity.started.count == 1)
        #expect(h.log.names().filter { $0 == "recording_started" }.count == 1)
        await h.store.stop(reason: .user)
    }

    @Test func refusesBelowStartMinimum() async {
        let h = Harness()
        h.freeBytes = 199_000_000
        await h.store.start()
        #expect(h.store.state == .idle)
        #expect(h.store.error == .noSpace)
        #expect(h.capture.startCount == 0)
        #expect(h.log.last("recording_failed")?["reason"] as? String == "no_space")
    }

    @Test func lowSpaceStopsAtChunkBoundary() async throws {
        let h = Harness()
        await h.store.start()
        h.freeBytes = 49_000_000
        h.run(30)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .idle)
        #expect(h.meetingFolders().count == 1)
        #expect(h.log.last("recording_stopped")?["reason"] as? String == "low_space")
    }

    @Test func writeFailureReportsOneFailureAndNoCleanStop() async {
        let h = Harness()
        await h.store.start()
        // The chunk folder vanishing makes the first chunk impossible to open.
        for folder in h.inProgressFolders() { try? FileManager.default.removeItem(at: folder) }
        h.run(1)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .idle)
        #expect(h.store.error == .engineError)
        #expect(h.log.events.filter { $0.0 == "recording_failed" }.count == 1)
        #expect(h.log.events.filter { $0.0 == "recording_stopped" }.isEmpty)
    }

    @Test func liveActivityFailureRefusesRecording() async {
        let h = Harness()
        h.activity.failOnStart = true
        await h.store.start()
        #expect(h.store.state == .idle)
        #expect(h.store.error == .liveActivityUnavailable)
        #expect(!h.capture.isCapturing)
        #expect(h.capture.stopCount >= 1)
        #expect(h.session.deactivateCount >= 1)
        #expect(h.inProgressFolders().isEmpty)
        #expect(h.meetingFolders().isEmpty)
        #expect(h.log.last("recording_failed")?["reason"] as? String == "engine_error")
        #expect(h.shared.active == false)
    }

    @Test func permissionDeniedRefuses() async {
        let h = Harness()
        h.permission = false
        await h.store.start()
        #expect(h.store.error == .permissionDenied)
        #expect(h.store.state == .idle)
        #expect(h.log.last("recording_failed")?["reason"] as? String == "permission_denied")
    }

    @Test func sessionActivationFailureRefuses() async {
        let h = Harness()
        h.session.failOnActivate = true
        await h.store.start()
        #expect(h.store.error == .sessionActivation)
        #expect(h.capture.startCount == 0)
        #expect(h.log.last("recording_failed")?["reason"] as? String == "session_activation")
    }

    @Test func engineStartFailureRefuses() async {
        let h = Harness()
        h.capture.throwOnStart = true
        await h.store.start()
        #expect(h.store.error == .engineError)
        #expect(h.store.state == .idle)
        #expect(h.inProgressFolders().isEmpty)
        #expect(h.activity.started.isEmpty)
        #expect(h.log.last("recording_failed")?["reason"] as? String == "engine_error")
    }

    @Test func liveActivityTracksPauseAndStop() async {
        let h = Harness()
        #expect(h.shared.active == false)
        await h.store.start()
        #expect(h.activity.started.count == 1)
        #expect(h.activity.started[0].isPaused == false)
        #expect(h.shared.active)
        h.run(12)
        await h.store.pause()
        #expect(h.activity.updates.last?.isPaused == true)
        #expect(abs((h.activity.updates.last?.pausedElapsed ?? 0) - 12) < 0.5)
        h.clock.advance(5)
        await h.store.resume()
        #expect(h.activity.updates.last?.isPaused == false)
        #expect(h.shared.active)
        let updatesBeforeStop = h.activity.updates.count
        h.run(7)
        await h.store.stop(reason: .user)
        #expect(h.activity.updates.count == updatesBeforeStop + 1)
        #expect(h.activity.updates.last?.isPaused == true)
        #expect(abs((h.activity.updates.last?.pausedElapsed ?? 0) - 19) < 0.5)
        #expect(h.activity.endCount == 1)
        #expect(h.shared.active == false)
        #expect(h.shared.startedAt == nil)
    }

    @Test func stopFromLiveActivityReportsReason() async {
        let h = Harness()
        await h.store.start()
        h.run(3)
        await h.store.pause()
        await h.store.stop(reason: .live_activity)
        #expect(h.store.state == .idle)
        #expect(h.log.last("recording_stopped")?["reason"] as? String == "live_activity")
        #expect(h.meetingFolders().count == 1)
    }

    @Test func levelPublishedAt15Hz() async {
        let h = Harness()
        var values: [Float] = []
        h.store.onLevel = { values.append($0) }
        await h.store.start()
        h.capture.emit(seconds: 1)
        #expect(abs(values.count - 15) <= 1)
        await h.store.pause()
        #expect(h.store.level == 0)
        let before = values.count
        h.capture.emit(seconds: 1)
        #expect(values.count == before)
        await h.store.stop(reason: .user)
    }

    @Test func controlAvailabilityFollowsState() async {
        let h = Harness()
        #expect(h.store.canRecord && !h.store.canPause && !h.store.canResume && !h.store.canStop)
        await h.store.start()
        #expect(!h.store.canRecord && h.store.canPause && !h.store.canResume && h.store.canStop)
        await h.store.pause()
        #expect(!h.store.canRecord && !h.store.canPause && h.store.canResume && h.store.canStop)
        await h.store.resume()
        await h.store.stop(reason: .user)
        #expect(h.store.canRecord && !h.store.canStop)
    }

    @Test func trackedEventsCarryNoPersonalData() async {
        let h = Harness()
        await h.store.start()
        h.run(2)
        await h.store.stop(reason: .user)
        h.permission = false
        await h.store.start()
        let allowed: [String: Set<String>] = [
            "recording_started": ["source", "language_hint", "locked", "folder_chosen"],
            "recording_stopped": ["duration_s", "gap_count", "size_mb", "reason"],
            "recording_failed": ["reason", "source"],
        ]
        #expect(h.log.events.count == 3)
        for event in h.log.events {
            let keys = Set(event.properties.keys)
            #expect(keys == allowed[event.name], "\(event.name) carried \(keys)")
        }
    }

    // MARK: Interruptions

    @Test func stopWhileInterruptedWritesMeeting() async throws {
        let h = Harness()
        await h.store.start()
        h.run(40)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        #expect(h.store.state == .interrupted)
        #expect(!h.capture.isCapturing)
        h.clock.advance(60)
        await h.store.stop(reason: .user)

        #expect(h.store.state == .idle)
        let folder = try #require(h.meetingFolders().first)
        for name in ["audio.m4a", "meta.json", "DONE.json"] {
            #expect(FileManager.default.fileExists(atPath: folder.appending(path: name).path))
        }
        let meta = try h.meta(of: folder)
        #expect(meta.gaps.count == 1)
        let gap = try #require(meta.gaps.first)
        #expect(gap.reason == .interruption)
        #expect(abs(gap.startS - 40) < 1 && abs(gap.endS - 100) < 1)
        #expect(abs(meta.durationS - 40) <= 1)
        #expect(h.log.last("recording_stopped")?["gap_count"] as? Int == 1)
        #expect(h.log.last("recording_interrupted")?["resumed"] as? String == "stopped")
        #expect(h.inProgressFolders().isEmpty)
    }

    @Test func interruptionKeepsLiveActivity() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        #expect(h.activity.updates.last?.interrupted == true)
        #expect(h.activity.endCount == 0)
        #expect(h.shared.active)
        await h.store.stop(reason: .user)
        #expect(h.activity.endCount == 1)
        #expect(h.shared.active == false)
    }

    @Test func resumeFailureWaitsForUser() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        h.session.failOnActivate = true
        h.interruptionEnded(shouldResume: true)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .interrupted)
        #expect(h.activity.updates.last?.interrupted == true)
        h.session.failOnActivate = false
        await h.store.resume()
        #expect(h.store.state == .recording)
        #expect(h.capture.isCapturing)
        #expect(h.activity.updates.last?.interrupted == false)
        #expect(h.log.last("recording_interrupted")?["resumed"] as? String == "user")
        await h.store.stop(reason: .user)
    }

    @Test func elapsedExcludesInterruption() async {
        let h = Harness()
        await h.store.start()
        h.run(10)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        h.clock.advance(30)
        h.interruptionEnded(shouldResume: true)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .recording)
        h.run(5)
        #expect(abs(h.store.elapsed - 15) < 0.5)
        await h.store.stop(reason: .user)
    }

    @Test func firstInterruptionResumesOnItsOwnSecondAsks() async throws {
        let h = Harness()
        await h.store.start()
        h.run(10)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        h.clock.advance(20)
        h.interruptionEnded(shouldResume: true)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .recording)
        #expect(h.capture.isCapturing)
        #expect(h.log.last("recording_interrupted")?["resumed"] as? String == "auto")
        h.run(10)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        h.clock.advance(20)
        h.interruptionEnded(shouldResume: true)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .interrupted)
        await h.store.stop(reason: .user)
        let meta = try h.meta(of: try #require(h.meetingFolders().first))
        #expect(meta.gaps.count == 2)
        #expect(h.log.events.filter { $0.name == "recording_interrupted" }.count == 2)
    }

    @Test func lostHeadsetKeepsRecordingWithoutGap() async throws {
        let h = Harness()
        await h.store.start()
        h.run(10)
        h.headsetLost()
        await h.store.waitUntilSettled()
        #expect(h.store.state == .recording)
        #expect(h.capture.isCapturing)
        #expect(h.capture.startCount == 2)
        h.run(5)
        await h.store.stop(reason: .user)
        let meta = try h.meta(of: try #require(h.meetingFolders().first))
        #expect(meta.gaps.isEmpty)
        #expect(h.log.names().contains("recording_interrupted") == false)
    }

    @Test func callWhilePausedAddsNoGap() async throws {
        let h = Harness()
        await h.store.start()
        h.run(10)
        await h.store.pause()
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        h.clock.advance(15)
        h.interruptionEnded(shouldResume: true)
        await h.store.waitUntilSettled()
        #expect(h.store.state == .paused)
        await h.store.resume()
        #expect(h.store.state == .recording)
        await h.store.stop(reason: .user)
        let meta = try h.meta(of: try #require(h.meetingFolders().first))
        #expect(meta.gaps.isEmpty)
    }

    @Test func engineConfigurationChangeRestartsCapture() async throws {
        let h = Harness()
        await h.store.start()
        h.run(10)
        h.engineConfigurationChanged()
        await h.store.waitUntilSettled()
        #expect(h.store.state == .recording)
        #expect(h.capture.isCapturing)
        #expect(h.capture.startCount == 2)
        h.run(5)
        await h.store.stop(reason: .user)
        let meta = try h.meta(of: try #require(h.meetingFolders().first))
        #expect(meta.gaps.isEmpty)
    }

    @Test func engineConfigurationChangeFailureWaitsWithRouteChangeGap() async throws {
        let h = Harness()
        await h.store.start()
        h.run(10)
        h.session.failOnActivate = true
        h.engineConfigurationChanged()
        await h.store.waitUntilSettled()
        #expect(h.store.state == .interrupted)
        #expect(h.activity.updates.last?.interrupted == true)
        h.clock.advance(20)
        h.session.failOnActivate = false
        await h.store.resume()
        await h.store.stop(reason: .user)
        let meta = try h.meta(of: try #require(h.meetingFolders().first))
        #expect(meta.gaps.first?.reason == .routeChange)
    }

    @Test func resumeFailureShowsDistinctErrorAndKeepsCard() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        let updates = h.activity.updates.count
        h.session.failOnActivate = true
        await h.store.resume()
        #expect(h.store.state == .interrupted)
        #expect(h.store.error == .cannotResumeYet)
        #expect(h.activity.updates.count == updates + 1)
        #expect(h.activity.updates.last?.interrupted == true)
        h.session.failOnActivate = false
        await h.store.resume()
        #expect(h.store.error == nil)
        await h.store.stop(reason: .user)
    }

    @Test func orphanedCardsEndedAtLaunchOnlyWhenIdle() async {
        let h = Harness()
        h.shared.active = true
        await h.store.clearOrphans()
        #expect(h.activity.orphanSweeps == 1)
        #expect(h.shared.active == false)
        await h.store.start()
        await h.store.clearOrphans()
        #expect(h.activity.orphanSweeps == 1)
        #expect(h.shared.active)
        await h.store.stop(reason: .user)
    }

    @Test func startPublishesFlagAndReloadsControls() async {
        let h = Harness()
        await h.store.start()
        #expect(h.shared.active)
        #expect(h.shared.isRecording(now: h.clock.now()))
        #expect(h.reloads == 1)
        #expect(h.activity.started.count == 1)
        await h.store.stop(reason: .user)
    }

    @Test func refusedStartLeavesFlagOffAndDoesNotReload() async {
        let denied = Harness()
        denied.permission = false
        await denied.store.start()
        #expect(denied.shared.active == false)
        #expect(denied.reloads == 0)

        let full = Harness()
        full.freeBytes = 0
        await full.store.start()
        #expect(full.shared.active == false)
        #expect(full.reloads == 0)

        let noCard = Harness()
        noCard.activity.failOnStart = true
        await noCard.store.start()
        #expect(noCard.shared.active == false)
        #expect(noCard.reloads == 0)
    }

    @Test func pauseAndInterruptionKeepFlagOn() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        await h.store.pause()
        #expect(h.shared.active)
        await h.store.resume()
        h.interruptionBegan()
        await h.store.waitUntilSettled()
        #expect(h.shared.active)
        #expect(h.reloads == 1)
        await h.store.stop(reason: .user)
    }

    @Test func stopClearsFlagAndReloads() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        await h.store.stop(reason: .user)
        #expect(h.shared.active == false)
        #expect(h.shared.startedAt == nil)
        #expect(h.reloads == 2)
    }

    @Test func failedSaveStopStillClearsFlagAndReloads() async {
        let h = Harness()
        await h.store.start()
        for folder in h.inProgressFolders() { try? FileManager.default.removeItem(at: folder) }
        h.run(1)
        await h.store.waitUntilSettled()
        #expect(h.shared.active == false)
        #expect(h.reloads == 2)
    }

    @Test func controlStopIsCountedAsControl() async {
        let h = Harness()
        await h.store.start()
        h.run(5)
        await h.store.stop(reason: .control)
        #expect(h.log.last("recording_stopped")?["reason"] as? String == "control")
        #expect(h.meetingFolders().count == 1)
    }

    @Test func clearOrphansClearsFlagAndReloads() async {
        let h = Harness()
        h.shared.active = true
        h.shared.startedAt = h.clock.now()
        await h.store.clearOrphans()
        #expect(h.shared.active == false)
        #expect(h.reloads == 1)
    }
}
