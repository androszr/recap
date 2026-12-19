import SwiftUI

/// A small status badge.
struct StatusChip: View {
    enum Kind: CaseIterable {
        case recorded, recovered, recording, paused, interrupted

        var title: String {
            switch self {
            case .recorded: "Recorded"
            case .recovered: "Recovered"
            case .recording: "Recording"
            case .paused: "Paused"
            case .interrupted: "Interrupted"
            }
        }

        var symbol: String {
            switch self {
            case .recorded: "checkmark.circle.fill"
            case .recovered: "arrow.counterclockwise.circle.fill"
            case .recording: "record.circle.fill"
            case .paused: "pause.circle.fill"
            case .interrupted: "phone.arrow.down.left.fill"
            }
        }

        var tint: Color {
            switch self {
            case .recording: RecapColor.recording
            case .recorded: RecapColor.accent
            case .recovered, .paused, .interrupted: RecapColor.textSecondary
            }
        }

        var accessibilityLabel: String {
            switch self {
            case .recorded: "Status: recorded"
            case .recovered: "Status: recovered after an unexpected stop"
            case .recording: "Status: recording"
            case .paused: "Status: paused"
            case .interrupted: "Status: interrupted"
            }
        }
    }

    let kind: Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let policy = MotionPolicy(reduceMotion: reduceMotion)
        Label(kind.title, systemImage: kind.symbol)
            .font(.recapChip)
            .foregroundStyle(kind.tint)
            .symbolEffect(.pulse, isActive: kind == .recording && policy.allowsSymbolBounce)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .background(RecapColor.chipFill(for: kind.tint), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.accessibilityLabel)
    }
}

#Preview {
    VStack(alignment: .leading) {
        ForEach(StatusChip.Kind.allCases, id: \.self) { StatusChip(kind: $0) }
    }
}
