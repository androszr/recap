import SwiftUI

extension View {
    /// The Liquid Glass surface every Bob Recap control sits on.
    /// Follows `GlassPolicy`: real glass, glass with a stronger edge, or a solid fill (never both).
    func recapGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(RecapGlassModifier(shape: shape, tint: tint, interactive: interactive))
    }

    /// The system glass button styles.
    @ViewBuilder
    func recapGlassButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.glassProminent).tint(RecapColor.accent)
        } else {
            buttonStyle(.glass)
        }
    }
}

/// The one glass dock at the bottom of the screen: language and record before a recording, language,
/// Pause or Resume and Stop during one. Its controls carry no glass of their own. With `morphs` on, the
/// same `glassEffectID` on both screens, inside `RecordFlowView`'s one glass container, lets the dock change
/// shape instead of being replaced; under Reduce Motion `morphs` is off and the screens cross-fade.
/// At accessibility text sizes it stacks into a rounded card so nothing is squeezed.
struct RecordDock<Content: View>: View {
    let namespace: Namespace.ID
    var morphs = true
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: Space.m))
            : AnyLayout(HStackLayout(spacing: Space.m))
        layout { content }
            .padding(.leading, stacked ? Space.l : Space.m)
            .padding(.trailing, stacked ? Space.l : Space.s)
            .padding(.vertical, RecordDockMetrics.verticalPadding(stacked: stacked))
            .modifier(DockShape(stacked: stacked))
            .modifier(DockMorph(enabled: morphs, namespace: namespace))
    }
}

/// The dock's vertical padding and the room a screen leaves under its last row for the floating dock.
enum RecordDockMetrics {
    static func verticalPadding(stacked: Bool) -> CGFloat { stacked ? Space.l : Space.s }

    /// What the list needed before the clearance followed the record button's size.
    static let minimumListClearance: CGFloat = 132

    /// The record button, the dock's padding above and below it, the dock's own bottom padding and a gap.
    static func listClearance(diameter: CGFloat, stacked: Bool) -> CGFloat {
        max(minimumListClearance, diameter + 2 * verticalPadding(stacked: stacked) + Space.l + Space.m)
    }
}

private struct DockMorph: ViewModifier {
    let enabled: Bool
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if enabled { content.glassEffectID("dock", in: namespace) } else { content }
    }
}

private struct DockShape: ViewModifier {
    let stacked: Bool

    func body(content: Content) -> some View {
        if stacked {
            content.recapGlass(in: RoundedRectangle(cornerRadius: Radius.card))
        } else {
            content.recapGlass(in: Capsule())
        }
    }
}

/// Glass shapes close together merge and morph as one.
struct RecapGlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GlassEffectContainer(spacing: Space.l) { content }
    }
}

private struct RecapGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        switch GlassPolicy.resolve(reduceTransparency: reduceTransparency, contrast: contrast) {
        case .glass:
            content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        case .glassWithBorder:
            content
                .glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
                .overlay { shape.stroke(RecapColor.strongSeparator, lineWidth: 1.5) }
        case .solid:
            content
                .background(shape.fill(RecapGlassFill.solid(tint: tint)))
                .overlay { shape.stroke(RecapColor.strongSeparator, lineWidth: 1) }
        }
    }
}

/// The fill a glass control gets when Reduce Transparency is on.
enum RecapGlassFill {
    static func solid(tint: Color?) -> Color {
        tint.map { RecapColor.surface.mix(with: $0, by: 0.25) } ?? RecapColor.surface
    }
}
