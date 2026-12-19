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

/// Glass shapes close together merge and morph as one.
struct RecapGlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GlassEffectContainer(spacing: Space.l) { content }
    }
}
