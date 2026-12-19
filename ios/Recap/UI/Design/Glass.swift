import SwiftUI

extension View {
    /// The Liquid Glass surface every Bob Recap control sits on.
    func recapGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
    }

    /// The system glass button styles.
    @ViewBuilder
    func recapGlassButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.glassProminent)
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
            .padding(.vertical, stacked ? Space.l : Space.s)
            .modifier(DockShape(stacked: stacked))
            .modifier(DockMorph(enabled: morphs, namespace: namespace))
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
