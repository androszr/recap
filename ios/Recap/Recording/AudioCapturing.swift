import AVFoundation
import os

/// The microphone seam. Buffers arrive on the main actor, already 48 kHz mono Float32.
protocol AudioCapturing: AnyObject {
    func start(onBuffer: @escaping @MainActor (AVAudioPCMBuffer) -> Void) throws
    func stop()
}

/// A buffer crossing from the real-time audio thread; it is handed over once and never touched again there.
nonisolated private struct SendableBuffer: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}

nonisolated private struct SendableConverter: @unchecked Sendable {
    let converter: AVAudioConverter
}

final class EngineAudioCapture: AudioCapturing {
    enum CaptureError: Error { case noConverter }

    nonisolated private static let log = Logger(subsystem: "recap", category: "audio-route")

    private let engine = AVAudioEngine()
    private var isRunning = false

    func start(onBuffer: @escaping @MainActor (AVAudioPCMBuffer) -> Void) throws {
        if isRunning {
            // The engine may have stopped itself (a configuration change); only a live one makes this a no-op.
            if engine.isRunning { return }
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            isRunning = false
        }
        let input = engine.inputNode
        // The phone-call filter changes the sound of a room; never use it.
        try input.setVoiceProcessingEnabled(false)
        let inputFormat = input.outputFormat(forBus: 0)
        Self.log.notice("start input rate \(Int(inputFormat.sampleRate), privacy: .public) channels \(Int(inputFormat.channelCount), privacy: .public)")
        guard let converter = AVAudioConverter(from: inputFormat, to: AudioFormat.current.processingFormat) else {
            throw CaptureError.noConverter
        }
        Self.installTap(on: input, format: inputFormat, converter: SendableConverter(converter: converter), deliver: onBuffer)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        isRunning = true
    }

    func stop() {
        guard isRunning || engine.isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    /// Runs on the real-time thread, so it is `nonisolated`; only the converted copy goes to the main queue.
    nonisolated private static func installTap(
        on node: AVAudioInputNode,
        format: AVAudioFormat,
        converter: SendableConverter,
        deliver: @escaping @MainActor (AVAudioPCMBuffer) -> Void
    ) {
        let target = AudioFormat.current.processingFormat
        let sendableDeliver = deliver
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            let rate = Int(format.sampleRate)
            guard rate > 0 else { return }
            let capacity = AVAudioFrameCount(Int(buffer.frameLength) * Int(target.sampleRate) / rate + 32)
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var supplied = false
            nonisolated(unsafe) let source = buffer
            var error: NSError?
            converter.converter.convert(to: out, error: &error) { _, status in
                if supplied {
                    status.pointee = .noDataNow
                    return nil
                }
                supplied = true
                status.pointee = .haveData
                return source
            }
            guard error == nil, out.frameLength > 0 else { return }
            let boxed = SendableBuffer(buffer: out)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { sendableDeliver(boxed.buffer) }
            }
        }
    }
}

/// Root-mean-square level, 0...1, one value per 3 200 frames (15 a second at 48 kHz).
nonisolated struct AudioLevelMeter: Sendable {
    static let framesPerValue = 3_200

    private var sumSquares: Float = 0
    private var count = 0

    init() {}

    /// Feeds samples; returns the values completed by them.
    mutating func process(_ samples: UnsafeBufferPointer<Float>) -> [Float] {
        var values: [Float] = []
        for sample in samples {
            sumSquares += sample * sample
            count += 1
            if count == Self.framesPerValue {
                values.append(min(1, (sumSquares / Float(count)).squareRoot()))
                sumSquares = 0
                count = 0
            }
        }
        return values
    }

    mutating func reset() {
        sumSquares = 0
        count = 0
    }
}
