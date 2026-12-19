import SwiftUI

/// The hero record button: a glassy disc with a red core.
struct RecordButton: View {
    enum Mode: Equatable { case idle, recording, paused }

    let mode: Mode
    let action: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var scaledDiameter: CGFloat = Metric.recordButtonDiameter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = 0

    static func accessibilityLabel(for mode: Mode) -> String {
        switch mode {
        case .idle: "Start recording"
        case .recording, .paused: "Stop recording"
        }
    }

    static func accessibilityHint(for mode: Mode) -> String {
        switch mode {
        case .idle: "Starts capturing the meeting"
        case .recording, .paused: "Stops and saves the meeting"
        }
    }

    private var diameter: CGFloat {
        min(max(scaledDiameter, Metric.recordButtonRange.lowerBound), Metric.recordButtonRange.upperBound)
    }

    private var isRecordingLike: Bool { mode != .idle }

    var body: some View {
        let policy = MotionPolicy(reduceMotion: reduceMotion)
        Button {
            bounce += 1
            action()
        } label: {
            ZStack {
                Circle().fill(RecapColor.recording.opacity(isRecordingLike ? 0.9 : 0.75))
                Image(systemName: isRecordingLike ? "stop.fill" : "record.circle.fill")
                    .font(.system(size: diameter * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: policy.allowsSymbolBounce ? bounce : 0)
            }
            .frame(width: diameter, height: diameter)
            .recapGlass(in: Circle(), tint: RecapColor.recording.opacity(0.35), interactive: true)
        }
        .buttonStyle(.plain)
        .frame(minWidth: diameter, minHeight: diameter)
        .contentShape(Circle())
        .recapAnimation(.stateChange, value: mode)
        .haptic(mode == .idle ? .recordStop : .recordStart, trigger: mode)
        .accessibilityLabel(Self.accessibilityLabel(for: mode))
        .accessibilityHint(Self.accessibilityHint(for: mode))
    }
}

#Preview {
    HStack {
        RecordButton(mode: .idle) {}
        RecordButton(mode: .recording) {}
        RecordButton(mode: .paused) {}
    }
    .padding()
}
