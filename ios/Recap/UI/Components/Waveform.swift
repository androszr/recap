import SwiftUI

/// A live scrolling sound wave. It advances only when `level` changes, so 15 Hz input scrolls at 15 Hz.
struct Waveform: View {
    let level: Float
    let isLive: Bool

    @State private var model: WaveformModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(level: Float, isLive: Bool, prefill: [Float] = []) {
        self.level = level
        self.isLive = isLive
        var seeded = WaveformModel()
        for value in prefill { seeded.append(value) }
        _model = State(initialValue: seeded)
    }

    var body: some View {
        let samples = model.displaySamples(reduceMotion: reduceMotion)
        let color = isLive ? RecapColor.recording : RecapColor.textSecondary.opacity(0.5)
        Canvas { context, size in
            let count = samples.count
            guard count > 0 else { return }
            let slot = size.width / CGFloat(count)
            let barWidth = max(slot * 0.6, 1)
            for (index, sample) in samples.enumerated() {
                let height = max(CGFloat(sample) * size.height, 3)
                let rect = CGRect(
                    x: CGFloat(index) * slot + (slot - barWidth) / 2,
                    y: (size.height - height) / 2,
                    width: barWidth,
                    height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(color))
            }
        }
        .frame(height: 72)
        .frame(maxWidth: .infinity)
        .animation(MotionPolicy(reduceMotion: reduceMotion).allowsWaveformAnimation
                   ? Motion.animation(for: .scroll, reduceMotion: false) : nil, value: samples)
        .onChange(of: level) { _, newValue in
            model.receive(newValue, isLive: isLive)
        }
        .accessibilityElement()
        .accessibilityLabel("Sound level")
        .accessibilityValue(LevelDescription(level: model.latest).spoken)
    }
}

#Preview("Live") {
    Waveform(level: 0.5, isLive: true, prefill: (0..<64).map { Float(abs(sin(Float($0) / 4))) })
        .padding()
}

#Preview("Paused") {
    Waveform(level: 0.5, isLive: false, prefill: (0..<64).map { Float(abs(sin(Float($0) / 4))) })
        .padding()
}
