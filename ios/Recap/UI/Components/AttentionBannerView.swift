import SwiftUI

/// The one banner above the meeting list, drawn as a Liquid Glass card with its buttons.
struct AttentionBannerView: View {
    let banner: AttentionBanner
    var onAction: (BannerAction) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var appeared = 0

    var body: some View {
        let policy = MotionPolicy(reduceMotion: reduceMotion)
        GlassEffectContainer(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(alignment: .top, spacing: Space.m) {
                    Image(systemName: banner.symbolName)
                        .font(.title3)
                        .foregroundStyle(Color.orange)
                        .symbolEffect(.bounce, value: policy.allowsSymbolBounce ? appeared : 0)
                        .accessibilityHidden(true)
                    Text(banner.message)
                        .font(.recapBody)
                        .foregroundStyle(RecapColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let layout = ReflowPolicy.layout(for: typeSize).container(spacing: Space.s)
                layout { buttons }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card))
        }
        .accessibilityElement(children: .contain)
        .sensoryFeedback(.warning, trigger: appeared)
        .onAppear { appeared += 1 }
    }

    @ViewBuilder private var buttons: some View {
        ForEach(Array(banner.actions.enumerated()), id: \.offset) { position, action in
            // A plain button on our own glass capsule, so the label is ordinary Text that scales with Dynamic Type.
            if position == 0 {
                Button { onAction(action) } label: {
                    label(action).foregroundStyle(primaryLabelColor)
                        .recapGlass(in: Capsule(), tint: RecapColor.accent, interactive: true)
                }
                .buttonStyle(.plain)
            } else {
                Button { onAction(action) } label: {
                    label(action).foregroundStyle(RecapColor.textPrimary)
                        .recapGlass(in: Capsule(), interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// White reads on real tinted glass only; on a solid or bordered fill the pale wash needs the primary text colour.
    private var primaryLabelColor: Color {
        GlassPolicy.resolve(reduceTransparency: reduceTransparency, contrast: contrast) == .glass ? .white : RecapColor.textPrimary
    }

    private func label(_ action: BannerAction) -> some View {
        Text(action.title)
            .font(.recapHeadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: Metric.minTapTarget)
            .padding(.horizontal, Space.l)
            .contentShape(Capsule())
    }
}
