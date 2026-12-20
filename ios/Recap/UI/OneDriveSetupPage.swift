import SwiftUI

/// The first-run page "Keep your meetings in OneDrive". Layout only; the words are `OneDriveSetupCopy`.
struct OneDriveSetupPage: View {
    var folder: OneDriveFolderModel
    var route: HandoffPolicy.Route = HandoffPolicy.mainRoute
    var onAdvance: () -> Void = {}
    @State private var showPicker = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var copy: OneDriveOnboardingContent { .make(route: route) }

    private var chosenName: String? {
        if case .ready(_, let name) = folder.state { name } else { nil }
    }

    var body: some View {
        VStack(spacing: Space.xl) {
            Image(systemName: route == .folder ? "folder.badge.plus" : "square.and.arrow.up")
                .font(.system(size: 72, weight: .regular))
                .foregroundStyle(RecapColor.accent)
                .symbolEffect(.bounce, value: reduceMotion ? 0 : folder.choiceCount)
                .padding(.top, Space.hero)
                .accessibilityHidden(true)
            Text(copy.title)
                .font(.recapTitle)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            GlassEffectContainer(spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.l) {
                    content
                }
                .padding(Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card))
            }
            actions
        }
        .padding(.horizontal, Space.xl)
        .padding(.bottom, Space.hero + Space.xl)
        .oneDriveFolderChooser(folder: folder, source: .onboarding, showPicker: $showPicker)
        .sensoryFeedback(.success, trigger: folder.choiceCount)
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .folder:
            ForEach(Array(OneDriveSetupCopy.steps(route).enumerated()), id: \.offset) { position, text in
                HStack(alignment: .top, spacing: Space.m) {
                    Text("\(position + 1)")
                        .font(.recapHeadline)
                        .foregroundStyle(RecapColor.accentText)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    Text(text).font(.recapBody)
                }
                .accessibilityElement(children: .combine)
            }
            if let tip = OneDriveSetupCopy.tip(route) {
                Label(tip, systemImage: "lightbulb")
                    .font(.recapCaption)
                    .foregroundStyle(RecapColor.textSecondary)
            }
            if let note = OneDriveSetupCopy.note(route) {
                Text(note).font(.recapCaption).foregroundStyle(RecapColor.textSecondary)
            }
            if let failure = OneDriveSectionState.pickFailure(folder.lastPickFailed) {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .font(.recapBody)
                    .foregroundStyle(Color.orange)
            }
            if let chosenName {
                Label(OneDriveSetupCopy.chosenLine(name: chosenName), systemImage: "checkmark.circle.fill")
                    .font(.recapHeadline)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : folder.choiceCount)
            }
        case .shareSheet:
            ForEach(Array(copy.bodyLines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.recapBody)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        let chosen = chosenName != nil
        let primary = OneDriveSetupCopy.primaryButton(route, chosen: chosen)
        Button {
            if route == .folder && !chosen { showPicker = true } else { onAdvance() }
        } label: {
            Text(primary)
                .font(.recapHeadline)
                .frame(maxWidth: .infinity, minHeight: Metric.minTapTarget)
        }
        .recapGlassButton(prominent: true)
        .accessibilityLabel(primary)
        if let later = OneDriveSetupCopy.secondaryButton(route, chosen: chosen) {
            Button(later) { onAdvance() }
                .buttonStyle(.glass)
                .accessibilityLabel(later)
        }
    }
}
