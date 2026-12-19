import SwiftUI

/// Spacing scale, in points.
enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let hero: CGFloat = 48
}

/// Corner radii, in points.
enum Radius {
    static let chip: CGFloat = 10
    static let control: CGFloat = 16
    static let card: CGFloat = 24
}

/// Sizes that matter for touch.
enum Metric {
    static let recordButtonDiameter: CGFloat = 76
    static let recordButtonRange: ClosedRange<CGFloat> = 72...104
    static let minTapTarget: CGFloat = 44
}
