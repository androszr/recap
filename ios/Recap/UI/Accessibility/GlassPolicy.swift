import SwiftUI

/// Glass, glass with a stronger edge, or a solid fill: from Reduce Transparency and Increase Contrast.
enum GlassPolicy: Equatable {
    case glass, glassWithBorder, solid

    static func resolve(reduceTransparency: Bool, contrast: ColorSchemeContrast) -> GlassPolicy {
        if reduceTransparency { return .solid }
        return contrast == .increased ? .glassWithBorder : .glass
    }
}
