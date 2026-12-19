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
