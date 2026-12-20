import SwiftUI

/// The hero record button: a red disc, on its own glass or, inside the record dock, on the dock's.
struct RecordButton: View {
    enum Mode: Equatable { case idle, recording, paused }

    let mode: Mode
    /// False inside the record dock, which is the glass; the button is then a solid red disc on it.
    var glass = true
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

    /// The haptic for a change of mode: start, stop, pause or resume. Nothing when the mode is unchanged.
    static func hapticEvent(from old: Mode, to new: Mode) -> HapticEvent? {
        switch (old, new) {
        case (.idle, .recording), (.idle, .paused): .recordStart
        case (.recording, .idle), (.paused, .idle): .recordStop
        case (.recording, .paused): .pause
        case (.paused, .recording): .resume
        default: nil
        }
    }

    /// The scaled diameter held inside the allowed range.
    static func diameter(scaled: CGFloat) -> CGFloat {
        min(max(scaled, Metric.recordButtonRange.lowerBound), Metric.recordButtonRange.upperBound)
    }

    private var diameter: CGFloat { Self.diameter(scaled: scaledDiameter) }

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
            .modifier(RecordGlass(enabled: glass))
        }
        .buttonStyle(.plain)
        .frame(minWidth: diameter, minHeight: diameter)
        .contentShape(Circle())
        .recapAnimation(.stateChange, value: mode)
        .sensoryFeedback(trigger: mode) { old, new in Self.hapticEvent(from: old, to: new)?.feedback }
        .accessibilityIdentifier(isRecordingLike ? AccessibilityID.stopButton : AccessibilityID.recordButton)
        .accessibilityLabel(Self.accessibilityLabel(for: mode))
        .accessibilityHint(Self.accessibilityHint(for: mode))
        .accessibilityShowsLargeContentViewer {
            Label(Self.accessibilityLabel(for: mode), systemImage: isRecordingLike ? "stop.fill" : "record.circle.fill")
        }
    }
}

/// The button's own glass, left off when it sits in the dock (no glass on glass).
private struct RecordGlass: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.recapGlass(in: Circle(), tint: RecapColor.recording.opacity(0.35), interactive: true)
        } else {
            content
        }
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
