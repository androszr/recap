import SwiftUI
import UIKit

/// The home record area: the hero record button bottom-centre with the language pill beside it, on glass.
/// Layout only: every decision comes from `RecordingScreenModel`.
struct RecordEntryView: View {
    let model: RecordingScreenModel
    @Binding var languageHint: LanguageHint
    let namespace: Namespace.ID
    let matchesGeometry: Bool
    let onRecord: () -> Void
    var onDismissBanner: () -> Void = {}

    var body: some View {
        VStack(spacing: Space.l) {
            Spacer(minLength: 0)
            if let banner = model.banner {
                BannerCard(banner: banner, onAction: openSettings, onDismiss: onDismissBanner)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            RecapGlassGroup {
                HStack(spacing: Space.xl) {
                    LanguagePill(selection: $languageHint)
                        .glassEffectID("pill", in: namespace)
                    RecordButton(mode: .idle, action: onRecord)
                        .recordMatched(in: namespace, enabled: matchesGeometry)
                        .disabled(model.state == .starting)
                }
                .padding(.horizontal, Space.xl)
                .padding(.vertical, Space.m)
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

/// A short plain message on glass, with an optional action.
struct BannerCard: View {
    let banner: RecordingScreenModel.Banner
    var onAction: () -> Void = {}
    var onDismiss: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the button drops under the text and takes the full width.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m)) : AnyLayout(HStackLayout(alignment: .center, spacing: Space.m))
        layout {
            HStack(alignment: .top, spacing: Space.m) {
                Image(systemName: banner.isWarning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(banner.isWarning ? Color.orange : RecapColor.textSecondary)
                    .accessibilityHidden(true)
                Text(banner.text)
                    .font(.recapBody)
                    .foregroundStyle(RecapColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let title = banner.actionTitle {
                Button(action: onAction) {
                    Text(title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, minHeight: Metric.minTapTarget)
                }
                .recapGlassButton()
            } else if let onDismiss {
                Button(action: onDismiss) {
                    Label("Dismiss message", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
                }
                .accessibilityLabel("Dismiss message")
            }
        }
        .padding(Space.l)
        .recapGlass(in: RoundedRectangle(cornerRadius: Radius.card))
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Shares one id between the hero button and the Stop button so the system animates between them.
    @ViewBuilder
    func recordMatched(in namespace: Namespace.ID, enabled: Bool, isSource: Bool = true) -> some View {
        if enabled {
            matchedGeometryEffect(id: "record", in: namespace, isSource: isSource)
                .glassEffectID("record", in: namespace)
        } else {
            self
        }
    }
}

private struct EntryPreviewHost: View {
    @Namespace private var namespace
    @State private var hint = LanguageHint.pl
    var recovered = 0
    var error: RecordingError?

    var body: some View {
        RecordEntryView(
            model: RecordingScreenModel(state: .idle, elapsed: 0, languageHint: hint, error: error, recoveredCount: recovered),
            languageHint: $hint, namespace: namespace, matchesGeometry: true, onRecord: {})
    }
}

#Preview("Light") { EntryPreviewHost(recovered: 1) }
#Preview("Dark") { EntryPreviewHost().preferredColorScheme(.dark) }
#Preview("AX5") { EntryPreviewHost(error: .noSpace).dynamicTypeSize(.accessibility5) }
