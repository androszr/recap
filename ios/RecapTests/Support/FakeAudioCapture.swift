import AVFoundation
import Foundation
@testable import Recap

/// A microphone that delivers 48 kHz mono buffers on demand, synchronously.
final class FakeAudioCapture: AudioCapturing {
    struct StartFailure: Error {}

    var throwOnStart = false
    private(set) var isCapturing = false
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var onBuffer: (@MainActor (AVAudioPCMBuffer) -> Void)?

    func start(onBuffer: @escaping @MainActor (AVAudioPCMBuffer) -> Void) throws {
        if throwOnStart { throw StartFailure() }
        startCount += 1
        isCapturing = true
        self.onBuffer = onBuffer
    }

    func stop() {
        stopCount += 1
        isCapturing = false
        onBuffer = nil
    }

    /// Delivers `seconds` of sound in 0.1 s buffers; does nothing when not capturing.
    func emit(seconds: Int, silence: Bool = false) {
        for _ in 0..<(seconds * 10) {
            guard let onBuffer else { return }
            onBuffer(Self.makeBuffer(frames: 4_800, silence: silence))
        }
    }

    static func makeBuffer(frames: Int, silence: Bool = false, amplitude: Float = 0.5) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: AudioFormat.current.processingFormat, frameCapacity: AVAudioFrameCount(frames))!
        buffer.frameLength = AVAudioFrameCount(frames)
        let samples = buffer.floatChannelData![0]
        for i in 0..<frames {
            samples[i] = silence ? 0 : amplitude * sinf(Float(i) * 2 * .pi * 440 / 48_000)
        }
        return buffer
    }
}

final class FakeClock: RecordingClock {
    var current = Date(timeIntervalSince1970: 1_800_000_000)
    func now() -> Date { current }
    func advance(_ seconds: TimeInterval) { current = current.addingTimeInterval(seconds) }
}

final class FakeAudioSession: AudioSessionControlling {
    struct ActivationFailure: Error {}
    var failOnActivate = false
    private(set) var activateCount = 0
    private(set) var deactivateCount = 0

    func activate() throws {
        if failOnActivate { throw ActivationFailure() }
        activateCount += 1
    }

    func deactivate() { deactivateCount += 1 }
}

final class FakeLiveActivity: LiveActivityControlling {
    var failOnStart = false
    private(set) var started: [RecordingActivityAttributes.ContentState] = []
    private(set) var updates: [RecordingActivityAttributes.ContentState] = []
    private(set) var endCount = 0
    private(set) var orphanSweeps = 0

    func start(meetingID: String, state: RecordingActivityAttributes.ContentState) throws {
        if failOnStart { throw LiveActivityError.unavailable }
        started.append(state)
    }

    func update(_ state: RecordingActivityAttributes.ContentState) async { updates.append(state) }
    func end() async { endCount += 1 }
    func endOrphans(except meetingID: String?) async { orphanSweeps += 1 }
}

final class EventLog {
    var events: [(name: String, properties: [String: any Sendable])] = []
    func names() -> [String] { events.map(\.name) }
    func last(_ name: String) -> [String: any Sendable]? { events.last { $0.name == name }?.properties }
}
