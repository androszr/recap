import AVFoundation
import Foundation
import Observation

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
    case permissionDenied, sessionActivation, noSpace, engineError, liveActivityUnavailable

    /// Words for the person.
    var message: String {
        switch self {
        case .permissionDenied: "Microphone access is off. Turn it on in Settings to record."
        case .sessionActivation: "The microphone is busy. Try again in a moment."
        case .noSpace: "Not enough free space to record. Free up some space and try again."
        case .engineError: "Recording could not continue."
        case .liveActivityUnavailable: "Recording needs Live Activities. Turn them on for this app in Settings and try again."
        }
    }

    /// The catalogue's `recording_failed.reason`.
    var eventReason: String {
        switch self {
        case .permissionDenied: "permission_denied"
        case .sessionActivation: "session_activation"
        case .noSpace: "no_space"
        case .engineError, .liveActivityUnavailable: "engine_error"
        }
    }
}

enum StopReason: String {
    case user, low_space, live_activity, intent
}

@MainActor @Observable
final class RecordingStore {
    enum State: Equatable { case idle, starting, recording, paused, finishing }

    private(set) var state: State = .idle
    private(set) var level: Float = 0
    private(set) var error: RecordingError?
    private(set) var languageHint: LanguageHint
    /// Called with every published level value (15 a second while recording).
    @ObservationIgnored var onLevel: ((Float) -> Void)?

    var canRecord: Bool { state == .idle }
    var canPause: Bool { state == .recording }
    var canResume: Bool { state == .paused }
    var canStop: Bool { state == .recording || state == .paused }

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
        track: @escaping (String, [String: any Sendable]) -> Void = { Analytics.track($0, $1) }
    ) {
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
    }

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

    func start(languageHint hint: LanguageHint? = nil) async {
        guard state == .idle else { return }
        state = .starting
        error = nil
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

        shared.active = true
        shared.startedAt = began
        state = .recording
        track("recording_started", [
            "source": "app_button",
            "language_hint": languageHint.rawValue,
            "locked": false,
        ])
    }

    private func refuse(_ reason: RecordingError, deactivate: Bool = true) {
        if deactivate { audioSession.deactivate() }
        error = reason
        state = .idle
        level = 0
        track("recording_failed", ["reason": reason.eventReason, "source": "app_button"])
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
        level = 0
        await liveActivity.update(activityState(isPaused: true, at: now))
    }

    func resume() async {
        guard state == .paused else { return }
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
        await liveActivity.update(activityState(isPaused: false, at: now))
    }

    // MARK: Stop

    func stop(reason: StopReason) async {
        guard state == .recording || state == .paused else { return }
        let now = clock.now()
        let duration = elapsed(at: now)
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
                    gaps: [],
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
        shared.active = false
        shared.startedAt = nil
        audioSession.deactivate()
        pausedSince = nil
        state = .idle

        if failed || endedByEngineError {
            endedByEngineError = false
            error = .engineError
            track("recording_failed", ["reason": RecordingError.engineError.eventReason, "source": "app_button"])
        } else {
            track("recording_stopped", [
                "duration_s": Int(duration.rounded()),
                "gap_count": 0,
                "size_mb": sizeBytes / 1_000_000,
                "reason": reason.rawValue,
            ])
        }
    }

    /// Waits for a stop the recorder started on its own (low space); for tests.
    func waitUntilSettled() async {
        await stopTask?.value
    }

    // MARK: Helpers

    private func activityState(isPaused: Bool, at date: Date) -> RecordingActivityAttributes.ContentState {
        let elapsedNow = isPaused ? (pausedSince.map { $0.timeIntervalSince(startedAt) - pausedTotal } ?? elapsed(at: date)) : date.timeIntervalSince(startedAt) - pausedTotal
        return RecordingActivityAttributes.ContentState(
            timerReference: date.addingTimeInterval(-elapsedNow),
            isPaused: isPaused,
            pausedElapsed: isPaused ? elapsedNow : 0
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
