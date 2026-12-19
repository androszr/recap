import SwiftUI

/// Side by side up to the largest ordinary size, stacked from the first accessibility size.
enum ReflowPolicy: Equatable {
    case inline, stacked

    static func layout(for size: DynamicTypeSize) -> ReflowPolicy {
        size >= .accessibility1 ? .stacked : .inline
    }

    /// The layout a two-up row uses at this size.
    func container(spacing: CGFloat, alignment: HorizontalAlignment = .leading) -> AnyLayout {
        switch self {
        case .inline: AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
        case .stacked: AnyLayout(VStackLayout(alignment: alignment, spacing: spacing))
        }
    }
}
