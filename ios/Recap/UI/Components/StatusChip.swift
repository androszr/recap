import SwiftUI

/// A small status badge.
struct StatusChip: View {
    enum Kind: CaseIterable {
        case recorded, recovered, recording, paused, interrupted
        case savedOnPhone, handedToOneDrive, uploaded, failed

        var title: String {
            switch self {
            case .recorded: "Recorded"
            case .recovered: "Recovered"
            case .recording: "Recording"
            case .paused: "Paused"
            case .interrupted: "Interrupted"
            case .savedOnPhone: "Saved on phone"
            case .handedToOneDrive: "Handed to OneDrive"
            case .uploaded: "Uploaded"
            case .failed: "Failed — tap to retry"
            }
        }

        var symbol: String {
            switch self {
            case .recorded: "checkmark.circle.fill"
            case .recovered: "arrow.counterclockwise.circle.fill"
            case .recording: "record.circle.fill"
            case .paused: "pause.circle.fill"
            case .interrupted: "phone.arrow.down.left.fill"
            case .savedOnPhone: "iphone"
            case .handedToOneDrive: "arrow.up.forward.circle.fill"
            case .uploaded: "checkmark.icloud.fill"
            case .failed: "exclamationmark.triangle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .recording: RecapColor.recording
            case .recorded, .handedToOneDrive, .uploaded: RecapColor.accent
            case .recovered, .paused, .interrupted, .savedOnPhone: RecapColor.textSecondary
            case .failed: Color.orange
            }
        }

        /// The colour of the words, darker or lighter than `tint` where the tint alone is too faint for small text.
        var textColor: Color {
            switch self {
            case .recording: RecapColor.recordingText
            case .failed: RecapColor.warningText
            case .recorded, .handedToOneDrive, .uploaded: RecapColor.accentText
            default: tint
            }
        }

        var accessibilityLabel: String {
            switch self {
            case .recorded: "Status: recorded"
            case .recovered: "Status: recovered after an unexpected stop"
            case .recording: "Status: recording"
            case .paused: "Status: paused"
            case .interrupted: "Status: interrupted"
            case .savedOnPhone: "Status: saved on this iPhone"
            case .handedToOneDrive: "Status: handed to OneDrive"
            case .uploaded: "Status: uploaded to OneDrive"
            case .failed: "Status: failed. Double tap to retry"
            }
        }
    }

    let kind: Kind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let policy = MotionPolicy(reduceMotion: reduceMotion)
        Label(kind.title, systemImage: kind.symbol)
            .labelStyle(.titleAndIcon)
            .font(.recapChip)
            .foregroundStyle(kind.textColor)
            .symbolEffect(.pulse, isActive: kind == .recording && policy.allowsSymbolBounce)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs)
            .background(RecapColor.chipFill(for: kind.tint), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.accessibilityLabel)
            .accessibilityHint(kind == .failed ? "Double-tap to retry" : "")
    }
}

#Preview {
    VStack(alignment: .leading) {
        ForEach(StatusChip.Kind.allCases, id: \.self) { StatusChip(kind: $0) }
    }
}
