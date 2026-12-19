import SwiftUI

/// The one banner above the meeting list, drawn as a Liquid Glass card with its buttons.
struct AttentionBannerView: View {
    let banner: AttentionBanner
    var onAction: (BannerAction) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s) { buttons }
                    VStack(alignment: .leading, spacing: Space.s) { buttons }
                }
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
            if position == 0 {
                Button { onAction(action) } label: { label(action) }
                    .buttonStyle(.glassProminent)
            } else {
                Button { onAction(action) } label: { label(action) }
                    .buttonStyle(.glass)
            }
        }
    }

    private func label(_ action: BannerAction) -> some View {
        Text(action.title)
            .font(.recapHeadline)
            .frame(minHeight: Metric.minTapTarget)
            .padding(.horizontal, Space.s)
    }
}
