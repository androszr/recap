import SwiftUI

/// Lays its subviews left to right and wraps to a new line when the next one does not fit, so a chip that
/// does not fit beside its neighbours moves down whole instead of being squeezed. A subview wider than the
/// row is proposed the row's width and wraps at word boundaries.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 4

    /// The origins and total size for items of these sizes. `maxWidth == nil` lays everything on one line.
    nonisolated static func arrange(
        sizes: [CGSize], maxWidth: CGFloat?, spacing: CGFloat, lineSpacing: CGFloat
    ) -> (origins: [CGPoint], size: CGSize) {
        guard !sizes.isEmpty else { return ([], .zero) }
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for size in sizes {
            if let maxWidth, x > 0, x + size.width > maxWidth {
                y += lineHeight + lineSpacing
                x = 0
                lineHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            usedWidth = max(usedWidth, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return (origins, CGSize(width: usedWidth, height: y + lineHeight))
    }

    private func measured(_ subviews: Subviews, width: CGFloat?) -> [CGSize] {
        subviews.map { subview in
            let ideal = subview.sizeThatFits(.unspecified)
            if let width, ideal.width > width {
                // Never narrower than the subview's own narrowest form (its longest word).
                let narrowest = subview.sizeThatFits(.zero).width
                return subview.sizeThatFits(ProposedViewSize(width: max(width, narrowest), height: nil))
            }
            return ideal
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        Self.arrange(
            sizes: measured(subviews, width: proposal.width), maxWidth: proposal.width,
            spacing: spacing, lineSpacing: lineSpacing).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = measured(subviews, width: proposal.width)
        let arranged = Self.arrange(sizes: sizes, maxWidth: bounds.width, spacing: spacing, lineSpacing: lineSpacing)
        for index in subviews.indices {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + arranged.origins[index].x, y: bounds.minY + arranged.origins[index].y),
                anchor: .topLeading,
                proposal: ProposedViewSize(sizes[index]))
        }
    }
}
