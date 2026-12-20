import Foundation

/// The last few seconds of sound levels, kept in memory only.
struct WaveformModel: Equatable {
    enum Loudness: Equatable {
        case silent, quiet, speaking, loud

        var spoken: String {
            switch self {
            case .silent: "silent"
            case .quiet: "quiet"
            case .speaking: "speaking"
            case .loud: "loud"
            }
        }
    }

    let capacity: Int
    private var buffer: [Float]

    init(capacity: Int = 64) {
        self.capacity = max(1, capacity)
        buffer = []
    }

    mutating func append(_ level: Float) {
        let clean: Float = level.isFinite ? min(max(level, 0), 1) : 0
        buffer.append(clean)
        if buffer.count > capacity { buffer.removeFirst(buffer.count - capacity) }
    }

    mutating func reset() { buffer.removeAll() }

    /// While paused the bars are kept, not added to; a new recording gets a new model.
    mutating func receive(_ level: Float, isLive: Bool) {
        if isLive { append(level) }
    }

    /// Oldest to newest, left-padded with zeros to `capacity`.
    var samples: [Float] {
        [Float](repeating: 0, count: capacity - buffer.count) + buffer
    }

    var latest: Float { buffer.last ?? 0 }

    /// Reduce Motion: a still row whose height follows the current level, shaped by a fixed symmetric envelope.
    func displaySamples(reduceMotion: Bool) -> [Float] {
        guard reduceMotion else { return samples }
        let last = Float(max(capacity - 1, 1))
        return (0..<capacity).map { index in
            let position = Float(index) / last
            let envelope = 0.35 + 0.65 * (1 - abs(position * 2 - 1))
            return latest * envelope
        }
    }

    var loudness: Loudness {
        switch latest {
        case ..<0.02: .silent
        case ..<0.15: .quiet
        case ..<0.6: .speaking
        default: .loud
        }
    }
}
