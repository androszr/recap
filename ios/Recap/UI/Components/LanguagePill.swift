import SwiftUI

/// The small PL / EN / Mixed switch.
struct LanguagePill: View {
    @Binding var selection: LanguageHint
    /// False inside the record dock, which is the glass.
    var glass = true

    static func short(_ hint: LanguageHint) -> String {
        switch hint {
        case .pl: "PL"
        case .en: "EN"
        case .mixed: "Mixed"
        }
    }

    static func name(_ hint: LanguageHint) -> String {
        switch hint {
        case .pl: "Polish"
        case .en: "English"
        case .mixed: "Polish and English"
        }
    }

    static func accessibilityLabel(_ hint: LanguageHint) -> String {
        "Meeting language: \(name(hint))"
    }

    var body: some View {
        Menu {
            Picker("Meeting language", selection: $selection) {
                ForEach(LanguageHint.allCases, id: \.self) { hint in
                    Text(Self.name(hint)).tag(hint)
                }
            }
        } label: {
            PillLabel(hint: selection, glass: glass)
        }
        .haptic(.selection, trigger: selection)
        .accessibilityIdentifier(AccessibilityID.languagePill)
        .accessibilityLabel("Meeting language")
        .accessibilityValue(Self.name(selection))
        .accessibilityHint("Double-tap to change")
    }
}

/// The visible face of the pill. A separate view so screen checks can render it: `ImageRenderer` draws a `Menu` as a placeholder.
struct PillLabel: View {
    let hint: LanguageHint
    var glass = true

    var body: some View {
        HStack(spacing: Space.xs) {
            Text(LanguagePill.short(hint)).font(.recapChip)
            Image(systemName: "chevron.up.chevron.down").font(.caption2)
        }
        .foregroundStyle(RecapColor.textPrimary)
        .padding(.horizontal, Space.m)
        .frame(minHeight: Metric.minTapTarget)
        .background {
            if !glass { Capsule().fill(RecapColor.textPrimary.opacity(0.08)) }
        }
        .modifier(PillGlass(enabled: glass))
    }
}

private struct PillGlass: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled { content.recapGlass(in: Capsule(), interactive: true) } else { content }
    }
}

#Preview {
    @Previewable @State var hint = LanguageHint.pl
    LanguagePill(selection: $hint)
}
