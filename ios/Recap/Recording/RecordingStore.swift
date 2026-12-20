import AVFoundation
import Foundation
import Observation
import os
import UIKit
import WidgetKit

protocol AudioSessionControlling: AnyObject {
    func activate() throws
    func deactivate()
}

final class SystemAudioSession: AudioSessionControlling {
    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothHFP, .defaultToSpeaker])
        try session.setActive(true)
    }

    func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

protocol RecordingClock {
    func now() -> Date
}

struct SystemRecordingClock: RecordingClock {
    func now() -> Date { Date() }
}

enum RecordingError: Error, Equatable {
    case permissionDenied, sessionActivation, noSpace, engineError, liveActivityUnavailable, cannotResumeYet

    /// Words for the person.
    var message: String {
        switch self {
        case .permissionDenied: "Microphone access is off. Turn it on in Settings to record."
        case .sessionActivation: "The microphone is busy. Try again in a moment."
        case .noSpace: "Not enough free space to record. Free up some space and try again."
        case .engineError: "Recording could not continue."
        case .cannotResumeYet: "Can't resume yet — try again after the call."
        case .liveActivityUnavailable: "Recording needs Live Activities. Turn them on for this app in Settings and try again."
        }
    }

    /// The catalogue's `recording_failed.reason`.
    var eventReason: String {
        switch self {
        case .permissionDenied: "permission_denied"
        case .sessionActivation: "session_activation"
        case .noSpace: "no_space"
        case .cannotResumeYet: "session_activation"
        case .engineError, .liveActivityUnavailable: "engine_error"
        }
    }
}

enum StopReason: String {
    case user, low_space, live_activity, intent, control
}

extension Notification.Name {
    /// Posted on the main actor the moment a start is accepted, before the audio session changes.
    nonisolated static let recordingWillStart = Notification.Name("recap.recordingWillStart")
}

@MainActor @Observable
final class RecordingStore {
    enum State: Equatable { case idle, starting, recording, paused, interrupted, finishing }

    private(set) var state: State = .idle
    private(set) var level: Float = 0
    private(set) var error: RecordingError?
    /// True after a recording ended because the phone was nearly full; cleared by the next start.
    private(set) var stoppedForLowSpace = false
    private(set) var languageHint: LanguageHint
    /// Called with every published level value (15 a second while recording).
    @ObservationIgnored var onLevel: ((Float) -> Void)?

    var canRecord: Bool { state == .idle }
    var canPause: Bool { state == .recording }
    var canResume: Bool { state == .paused || state == .interrupted }
    var canStop: Bool { state == .recording || state == .paused || state == .interrupted }

    @ObservationIgnored private let capture: any AudioCapturing
    @ObservationIgnored private let audioSession: any AudioSessionControlling
    @ObservationIgnored private let liveActivity: any LiveActivityControlling
    @ObservationIgnored private let clock: any RecordingClock
    @ObservationIgnored private let freeBytes: () -> Int64
    @ObservationIgnored private let micPermission: () async -> Bool
    @ObservationIgnored private let inProgressRoot: URL
    @ObservationIgnored private let writer: MeetingFolderWriter
    @ObservationIgnored private let shared: SharedState
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let track: (String, [String: any Sendable]) -> Void
    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored private let isLocked: () -> Bool
    @ObservationIgnored private let folderChosen: () -> Bool
    /// Ends the "Tap to start" card; every start, from any button, passes through it.
    @ObservationIgnored private let endTapCard: () async -> Void
    /// Where the current (or last attempted) recording was started from.
    @ObservationIgnored private var source: RecordingSource = .appButton
    /// When false, a refused microphone session is left for the intent coordinator to count.
    @ObservationIgnored private var reportsSessionFailure = true

    @ObservationIgnored private var chunks: ChunkWriter?
    @ObservationIgnored private var meter = AudioLevelMeter()
    @ObservationIgnored private var meetingID = UUID()
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var pausedTotal: TimeInterval = 0
    @ObservationIgnored private var pausedSince: Date?
    @ObservationIgnored private var stopRequested = false
    /// Set when a write failure ends the recording, so that stop reports one failure and no clean stop.
    @ObservationIgnored private var endedByEngineError = false
    @ObservationIgnored private var stopTask: Task<Void, Never>?
    /// The fixed interruption rule's memory for this recording, and the gaps it has closed so far.
    @ObservationIgnored private var policy = InterruptionPolicy.State.recording
    @ObservationIgnored private var gaps: [MeetingGap] = []
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    /// Asks Control Center to read the shared flag again.
    @ObservationIgnored private let reloadControls: () -> Void
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private var resumeLabel = "user"
    /// The launch-time rescue; a start waits for it so it can never meet a live session's folder.
    @ObservationIgnored private var startupGate: Task<Void, Never>?

    init(
        capture: any AudioCapturing,
        audioSession: any AudioSessionControlling,
        liveActivity: any LiveActivityControlling,
        clock: any RecordingClock = SystemRecordingClock(),
        freeBytes: @escaping () -> Int64 = { DiskSpace.freeBytes() },
        micPermission: @escaping () async -> Bool = { await AVAudioApplication.requestRecordPermission() },
        inProgressRoot: URL,
        writer: MeetingFolderWriter,
        shared: SharedState = SharedState(),
        defaults: UserDefaults = .standard,
        languageHint: LanguageHint? = nil,
        notificationCenter: NotificationCenter = .default,
        isLocked: @escaping () -> Bool = { !UIApplication.shared.isProtectedDataAvailable },
        endTapCard: @escaping () async -> Void = { await TapToStartCard.end() },
        track: @escaping (String, [String: any Sendable]) -> Void = { Analytics.track($0, $1) },
        folderChosen: @escaping () -> Bool = { false },
        reloadControls: @escaping () -> Void = { ControlCenter.shared.reloadAllControls() }
    ) {
        self.reloadControls = reloadControls
        self.folderChosen = folderChosen
        self.capture = capture
        self.audioSession = audioSession
        self.liveActivity = liveActivity
        self.clock = clock
        self.freeBytes = freeBytes
        self.micPermission = micPermission
        self.inProgressRoot = inProgressRoot
        self.writer = writer
        self.shared = shared
        self.defaults = defaults
        self.languageHint = languageHint ?? LanguageHint.storedDefault(in: defaults)
        self.track = track
        self.isLocked = isLocked
        self.endTapCard = endTapCard
        self.notificationCenter = notificationCenter
    }

    /// Makes every start wait until `task` (the rescue of unfinished recordings) is done.
    func holdStarts(until task: Task<Void, Never>) { startupGate = task }

    /// At launch, after the rescue: ends cards a dead process left (their Resume button would do nothing) and clears the shared flag.
    func clearOrphans() async {
        guard state == .idle || state == .starting else { return }
        await liveActivity.endOrphans(except: nil)
        publish(active: false, startedAt: nil)
    }

    /// The one writer of the shared flag; every change asks Control Center to refresh.
    private func publish(active: Bool, startedAt: Date?) {
        shared.active = active
        shared.startedAt = startedAt
        reloadControls()
    }

    /// The recording in progress, if any; the rescue must leave its folder alone.
    var activeSessionID: UUID? { state == .idle ? nil : meetingID }

    /// Recording time so far, leaving out every pause.
    func elapsed(at date: Date) -> TimeInterval {
        guard state != .idle, state != .starting else { return 0 }
        let currentPause = pausedSince.map { date.timeIntervalSince($0) } ?? 0
        return max(0, date.timeIntervalSince(startedAt) - pausedTotal - currentPause)
    }

    var elapsed: TimeInterval { elapsed(at: clock.now()) }

    // MARK: Language

    func setLanguageHint(_ hint: LanguageHint) {
        guard state != .finishing else { return }
        languageHint = hint
        defaults.set(hint.rawValue, forKey: LanguageHint.defaultsKey)
        try? chunks?.setLanguageHint(hint)
    }

    // MARK: Start

    func start(languageHint hint: LanguageHint? = nil, source: RecordingSource = .appButton, reportsSessionFailure: Bool = true) async {
        guard state == .idle else { return }
        state = .starting
        // Before the session turns to recording: a meeting playing in the background must stop now,
        // not when a backgrounded screen next redraws.
        notificationCenter.post(name: .recordingWillStart, object: nil)
        stoppedForLowSpace = false
        self.source = source
        self.reportsSessionFailure = reportsSessionFailure
        error = nil
        await startupGate?.value
        if let hint { languageHint = hint }

        guard await micPermission() else { return refuse(.permissionDenied) }
        guard DiskSpace.canStart(freeBytes: freeBytes()) else { return refuse(.noSpace) }

        let id = UUID()
        let began = clock.now()
        do {
            try audioSession.activate()
        } catch {
            return refuse(.sessionActivation)
        }

        let folder = inProgressRoot.appending(path: id.uuidString, directoryHint: .isDirectory)
        func abandon(_ reason: RecordingError) {
            capture.stop()
            audioSession.deactivate()
            try? FileManager.default.removeItem(at: folder)
            chunks = nil
            refuse(reason, deactivate: false)
        }

        do {
            chunks = try ChunkWriter(
                directory: folder,
                session: SessionFile(id: id.uuidString, languageHint: languageHint, startedAt: began)
            )
        } catch {
            return abandon(.engineError)
        }

        meetingID = id
        startedAt = began
        pausedTotal = 0
        pausedSince = nil
        stopRequested = false
        endedByEngineError = false
        policy = .recording
        gaps = []
        resumeLabel = "user"
        meter.reset()

        do {
            try capture.start { [weak self] buffer in self?.ingest(buffer) }
        } catch {
            return abandon(.engineError)
        }

        // Never invisible: no Live Activity, no recording.
        do {
            try liveActivity.start(meetingID: id.uuidString, state: activityState(isPaused: false, at: began))
        } catch {
            return abandon(.liveActivityUnavailable)
        }

        publish(active: true, startedAt: began)
        state = .recording
        subscribe()
        await endTapCard()
        track("recording_started", RecordingEvents.started(source: source, languageHint: languageHint, locked: isLocked(), folderChosen: folderChosen()))
    }

    private func refuse(_ reason: RecordingError, deactivate: Bool = true) {
        if deactivate { audioSession.deactivate() }
        error = reason
        state = .idle
        level = 0
        if reason == .sessionActivation && !reportsSessionFailure { return }
        track("recording_failed", RecordingEvents.failed(reason: reason.eventReason, source: source))
    }

    // MARK: Buffers

    private func ingest(_ buffer: AVAudioPCMBuffer) {
        guard state == .recording, !stopRequested, let chunks else { return }
        do {
            let completed = try chunks.append(buffer)
            if completed > 0, DiskSpace.mustStop(freeBytes: freeBytes()) {
                stopRequested = true
                stopTask = Task { await self.stop(reason: .low_space) }
                return
            }
        } catch {
            stopRequested = true
            endedByEngineError = true
            stopTask = Task { await self.stop(reason: .user) }
            return
        }
        if let samples = buffer.floatChannelData?[0] {
            let values = meter.process(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
            for value in values {
                level = value
                onLevel?(value)
            }
        }
    }

    // MARK: Pause and resume

    func pause() async {
        guard state == .recording else { return }
        capture.stop()
        chunks?.closeChunk()
        let now = clock.now()
        pausedSince = now
        state = .paused
        policy.phase = .paused
        level = 0
        await liveActivity.update(activityState(isPaused: true, at: now))
    }

    /// `source` is what the catalogue calls `resumed`: `user`, or `live_activity` for the Lock Screen button.
    func resume(source: String = "user") async {
        if state == .interrupted {
            guard restartCapture() else {
                error = .cannotResumeYet
                // Keep the card coherent: still waiting, timer frozen.
                await liveActivity.update(activityState(isPaused: true, interrupted: true, at: clock.now()))
                return
            }
            error = nil
            resumeLabel = source
            await handle(.userResumed)
            return
        }
        guard state == .paused else { return }
        // A call during the pause may have deactivated the session.
        try? audioSession.activate()
        do {
            try capture.start { [weak self] buffer in self?.ingest(buffer) }
        } catch {
            self.error = .engineError
            return
        }
        let now = clock.now()
        if let since = pausedSince { pausedTotal += now.timeIntervalSince(since) }
        pausedSince = nil
        state = .recording
        policy.phase = .recording
        await liveActivity.update(activityState(isPaused: false, at: now))
    }

    // MARK: Stop

    func stop(reason: StopReason) async {
        guard state == .recording || state == .paused || state == .interrupted else { return }
        let now = clock.now()
        let duration = elapsed(at: now)
        stoppedForLowSpace = reason == .low_space
        unsubscribe()
        apply(.stopped, at: now)
        state = .finishing
        stopRequested = true
        level = 0
        capture.stop()
        chunks?.closeChunk()
        // Freeze the Lock Screen timer while the pieces are joined and saved.
        await liveActivity.update(RecordingActivityAttributes.ContentState(
            timerReference: now.addingTimeInterval(-duration),
            isPaused: true,
            pausedElapsed: duration
        ))

        var failed = false
        var sizeBytes = 0
        if let chunks {
            do {
                let stitched = chunks.directory.appending(path: "stitched", directoryHint: .isDirectory)
                    .appending(path: MeetingFolder.audioFile)
                _ = try await AudioStitcher.stitch(chunks: chunks.chunkURLs, to: stitched)
                var meta = MeetingMeta(
                    id: meetingID,
                    startedAt: startedAt,
                    endedAt: now,
                    durationS: duration,
                    gaps: gaps,
                    recovered: false,
                    languageHint: chunks.session.languageHint,
                    audio: AudioFormat.current.audioInfo,
                    appVersion: Bundle.main.infoString("CFBundleShortVersionString"),
                    appBuild: Bundle.main.infoString("CFBundleVersion"),
                    device: Self.hardwareModel()
                )
                meta.endedAt = now
                sizeBytes = (try? FileManager.default.attributesOfItem(atPath: stitched.path(percentEncoded: false))[.size] as? Int) ?? 0
                try writer.write(audio: stitched, meta: meta)
                try? FileManager.default.removeItem(at: chunks.directory)
            } catch {
                // The pieces stay in InProgress/<id>/ for recovery.
                failed = true
            }
        }
        chunks = nil

        await liveActivity.end()
        publish(active: false, startedAt: nil)
        audioSession.deactivate()
        pausedSince = nil
        state = .idle

        if failed || endedByEngineError {
            endedByEngineError = false
            error = .engineError
            track("recording_failed", RecordingEvents.failed(reason: RecordingError.engineError.eventReason, source: source))
        } else {
            track("recording_stopped", [
                "duration_s": Int(duration.rounded()),
                "gap_count": gaps.count,
                "size_mb": sizeBytes / 1_000_000,
                "reason": reason.rawValue,
            ])
        }
    }

    /// Waits for a stop the recorder started on its own (low space) and for queued interruptions; for tests.
    func waitUntilSettled() async {
        await eventTask?.value
        await stopTask?.value
    }

    // MARK: Interruptions

    nonisolated private static let log = Logger(subsystem: "recap", category: "audio-route")

    private func subscribe() {
        unsubscribe()
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification, .AVAudioEngineConfigurationChange] {
            let token = notificationCenter.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                Self.log.notice("notification \(note.name.rawValue, privacy: .public)")
                guard let event = InterruptionEvent(notification: note) else { return }
                // Notifications arrive on whatever thread the system chose; the store only moves on the main actor.
                if Thread.isMainThread {
                    MainActor.assumeIsolated { self?.enqueue(event) }
                } else {
                    Task { @MainActor in self?.enqueue(event) }
                }
            }
            observers.append(token)
        }
    }

    private func unsubscribe() {
        for token in observers { notificationCenter.removeObserver(token) }
        observers = []
    }

    /// One event at a time, in the order they came.
    private func enqueue(_ event: InterruptionEvent) {
        let previous = eventTask
        eventTask = Task { [weak self] in
            await previous?.value
            await self?.handle(event)
        }
    }

    /// The synchronous half of an event: the rule decides, the chunk closes, the gap is kept and written.
    @discardableResult
    private func apply(_ event: InterruptionEvent, at now: Date) -> InterruptionPolicy.Decision {
        let seconds = max(0, now.timeIntervalSince(startedAt))
        let decision = InterruptionPolicy.decide(event, state: policy, now: seconds)
        policy = decision.state
        if decision.state.phase == .interrupted, state == .recording {
            // Close the open chunk before anything else: it is the only thing a kill during a call can cost.
            capture.stop()
            chunks?.closeChunk()
            level = 0
            pausedSince = now
            state = .interrupted
        } else if decision.state.phase == .recording, state == .interrupted {
            if let since = pausedSince { pausedTotal += now.timeIntervalSince(since) }
            pausedSince = nil
            state = .recording
        }
        if let gap = decision.closedGap {
            gaps.append(gap)
            try? chunks?.setGaps(gaps)
            let how: String
            switch event {
            case .resumed: how = "auto"
            case .stopped: how = "stopped"
            default: how = resumeLabel
            }
            track("recording_interrupted", [
                "reason": gap.reason.rawValue,
                "resumed": how,
                "gap_s": Int((gap.endS - gap.startS).rounded()),
            ])
        }
        return decision
    }

    func handle(_ event: InterruptionEvent) async {
        guard state == .recording || state == .paused || state == .interrupted else { return }
        let before = state
        let now = clock.now()
        let openGapBefore = policy.openGap?.reason
        let decision = apply(event, at: now)
        if decision.state.openGap != nil, openGapBefore == nil {
            Self.log.notice("gap opened \(String(describing: decision.state.openGap?.reason), privacy: .public)")
        }
        if event == .began, let reason = openGapBefore {
            Self.log.notice("began while interrupted, open gap \(String(describing: reason), privacy: .public)")
        }
        if state != before {
            // Never ended here: the card stays up for the whole interruption.
            await liveActivity.update(activityState(isPaused: state == .interrupted, interrupted: state == .interrupted, at: now))
        }
        guard decision.action == .resumeSession else { return }
        let restarted = restartCapture()
        Self.log.notice("restart \(String(describing: event), privacy: .public) \(restarted ? "ok" : "failed", privacy: .public)")
        if event == .routeLost {
            if !restarted { await handle(.resumeFailed) }
        } else {
            await handle(restarted ? .resumed : .resumeFailed)
        }
    }

    /// Reactivates the session and starts the microphone again, on whatever input is there now.
    private func restartCapture() -> Bool {
        do {
            try audioSession.activate()
            capture.stop()
            try capture.start { [weak self] buffer in self?.ingest(buffer) }
            return true
        } catch {
            return false
        }
    }

    // MARK: Helpers

    private func activityState(isPaused: Bool, interrupted: Bool = false, at date: Date) -> RecordingActivityAttributes.ContentState {
        let elapsedNow = isPaused ? (pausedSince.map { $0.timeIntervalSince(startedAt) - pausedTotal } ?? elapsed(at: date)) : date.timeIntervalSince(startedAt) - pausedTotal
        return RecordingActivityAttributes.ContentState(
            timerReference: date.addingTimeInterval(-elapsedNow),
            isPaused: isPaused,
            pausedElapsed: isPaused ? elapsedNow : 0,
            interrupted: interrupted
        )
    }

    private static func hardwareModel() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

extension RecordingStore: RecordingControlling {
    /// The start the intents use: a refused microphone session is counted by the coordinator, not here.
    func start(source: RecordingSource) async {
        await start(languageHint: nil, source: source, reportsSessionFailure: false)
    }
}
