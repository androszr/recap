import AVFoundation
import Foundation
import Observation

/// The seam between the player and the system's audio player, so tests drive a fake.
@MainActor
protocol AudioPlaying: AnyObject {
    var duration: TimeInterval { get }
    var currentTime: TimeInterval { get }
    var isPlaying: Bool { get }
    var rate: Float { get set }
    func play()
    func pause()
    func seek(to time: TimeInterval)
}

/// `AVAudioPlayer` with rate control on. It never touches the audio session.
@MainActor
final class SystemAudioPlayer: AudioPlaying {
    private let player: AVAudioPlayer

    init?(url: URL) {
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.enableRate = true
        player.prepareToPlay()
        self.player = player
    }

    var duration: TimeInterval { player.duration }
    var currentTime: TimeInterval { player.currentTime }
    var isPlaying: Bool { player.isPlaying }
    var rate: Float {
        get { player.rate }
        set { player.rate = newValue }
    }
    func play() {
        // Idle recorder (the model blocks playback otherwise): `.playback` so the silent switch does not mute it.
        // Left active on stop; the recorder sets `.playAndRecord` itself when a recording starts.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
        player.play()
    }
    func pause() { player.pause() }
    func seek(to time: TimeInterval) { player.currentTime = time }
}

enum PlaybackSpeed: CaseIterable, Equatable {
    case x1, x1_5, x2

    var rate: Float {
        switch self {
        case .x1: 1.0
        case .x1_5: 1.5
        case .x2: 2.0
        }
    }

    var next: PlaybackSpeed {
        switch self {
        case .x1: .x1_5
        case .x1_5: .x2
        case .x2: .x1
        }
    }

    var label: String {
        switch self {
        case .x1: "1×"
        case .x1_5: "1.5×"
        case .x2: "2×"
        }
    }

    var spoken: String {
        switch self {
        case .x1: "1 times"
        case .x1_5: "1.5 times"
        case .x2: "2 times"
        }
    }
}

@MainActor @Observable
final class PlayerModel {
    /// Within this many seconds of the end counts as having finished.
    static let endTolerance: TimeInterval = 0.25

    private var player: (any AudioPlaying)?

    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var isPlaying = false
    private(set) var speed: PlaybackSpeed = .x1
    private(set) var isScrubbing = false
    private(set) var scrubTime: TimeInterval = 0
    /// Counts finished scrubs, for the haptic.
    private(set) var scrubEnds = 0

    /// True while a recording runs: the recorder owns the audio session, so playback stays off.
    var isBlocked = false {
        didSet { if isBlocked { pause() } }
    }

    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored nonisolated(unsafe) private var startObserver: (any NSObjectProtocol)?

    init(player: (any AudioPlaying)? = nil, notificationCenter: NotificationCenter = .default) {
        self.notificationCenter = notificationCenter
        if let player { load(player) }
        // A start from Siri or the Action button can come while this plays in the background, where the
        // screen's own `isBlocked` update may not run; pause here, synchronously, before the recorder takes the session.
        startObserver = notificationCenter.addObserver(forName: .recordingWillStart, object: nil, queue: nil) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.pause() }
            } else {
                Task { @MainActor in self?.pause() }
            }
        }
    }

    deinit {
        if let startObserver { notificationCenter.removeObserver(startObserver) }
    }

    func load(_ player: any AudioPlaying) {
        self.player = player
        duration = max(player.duration, 0)
        currentTime = 0
        player.rate = speed.rate
    }

    var isEnabled: Bool { player != nil && duration > 0 }
    var canPlay: Bool { isEnabled && !isBlocked }

    /// What the scrubber and the time labels show.
    var displayTime: TimeInterval { isScrubbing ? scrubTime : currentTime }

    func toggle() {
        guard canPlay, let player else { return }
        if isPlaying {
            pause()
        } else {
            player.rate = speed.rate
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        guard isPlaying else { return }
        player?.pause()
        isPlaying = false
    }

    func stop() {
        pause()
    }

    func skip(by seconds: TimeInterval) {
        guard isEnabled, let player else { return }
        let target = min(max(player.currentTime + seconds, 0), duration)
        player.seek(to: target)
        currentTime = target
    }

    func beginScrub() {
        guard isEnabled else { return }
        isScrubbing = true
        scrubTime = currentTime
    }

    func scrub(to time: TimeInterval) {
        guard isScrubbing else { return }
        scrubTime = min(max(time, 0), duration)
    }

    func endScrub() {
        guard isScrubbing, let player else { return }
        isScrubbing = false
        player.seek(to: scrubTime)
        currentTime = scrubTime
        scrubEnds += 1
    }

    func cycleSpeed() {
        speed = speed.next
        player?.rate = speed.rate
    }

    /// Called about ten times a second while playing.
    func tick() {
        guard let player, !isScrubbing else { return }
        if isPlaying, !player.isPlaying || player.currentTime >= duration {
            isPlaying = false
            if player.currentTime >= duration - Self.endTolerance {
                // The audio ran out: stop at the start, ready to play again.
                player.pause()
                player.seek(to: 0)
                currentTime = 0
            } else {
                // Paused from outside (a call, an alarm): keep the position.
                currentTime = player.currentTime
            }
            return
        }
        currentTime = player.currentTime
    }
}
