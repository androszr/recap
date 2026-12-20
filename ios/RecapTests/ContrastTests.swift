import SwiftUI
import Testing
import UIKit
@testable import Recap

/// WCAG contrast of every text colour on the surfaces it sits on, in light and dark, normal and increased contrast.
@MainActor
struct ContrastTests {
    private struct Look {
        let name: String
        let traits: UITraitCollection

        init(_ name: String, style: UIUserInterfaceStyle, contrast: UIAccessibilityContrast) {
            self.name = name
            traits = UITraitCollection(traitsFrom: [
                UITraitCollection(userInterfaceStyle: style), UITraitCollection(accessibilityContrast: contrast),
            ])
        }
    }

    private static let looks = [
        Look("light", style: .light, contrast: .normal),
        Look("dark", style: .dark, contrast: .normal),
        Look("light-high", style: .light, contrast: .high),
        Look("dark-high", style: .dark, contrast: .high),
    ]

    private func rgba(_ color: Color, _ traits: UITraitCollection) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
    }

    private func blend(_ top: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat), over bottom: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat))
        -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        (top.r * top.a + bottom.r * (1 - top.a), top.g * top.a + bottom.g * (1 - top.a), top.b * top.a + bottom.b * (1 - top.a), 1)
    }

    private func luminance(_ c: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)) -> CGFloat {
        func channel(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    /// The WCAG ratio of `text` on `surface`, with an optional tinted wash between them (a chip's fill).
    private func ratio(_ text: Color, on surface: Color, wash: Color? = nil, _ traits: UITraitCollection) -> CGFloat {
        var background = rgba(surface, traits)
        background.a = 1
        if let wash { background = blend(rgba(wash, traits), over: background) }
        let foreground = blend(rgba(text, traits), over: background)
        let a = luminance(foreground), b = luminance(background)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    @Test func bodyTextPassesOnBothSurfaces() {
        let text: [(String, Color)] = [
            ("primary", RecapColor.textPrimary), ("secondary", RecapColor.textSecondary),
            ("accentText", RecapColor.accentText), ("warning", RecapColor.warningText), ("recording", RecapColor.recordingText),
            // The app's tint: toolbar and text buttons draw their words in it.
            ("accent", RecapColor.accent),
        ]
        for look in Self.looks {
            for (name, color) in text {
                for surface in [RecapColor.surface, RecapColor.groupedSurface] {
                    let value = ratio(color, on: surface, look.traits)
                    #expect(value >= 4.5, "\(name) on a surface in \(look.name): \(value)")
                }
            }
        }
    }

    /// The fill green carries white text (primary buttons). Small green text uses `accentText`.
    @Test func whiteTextPassesOnTheAccentFill() {
        for look in Self.looks {
            let value = ratio(.white, on: RecapColor.accent, look.traits)
            #expect(value >= 4.5, "white on accent in \(look.name): \(value)")
        }
    }

    /// The recording screen is dark in every look, so its text is measured on the stage in dark traits.
    @Test func textPassesOnTheRecordingStage() {
        let dark = [
            Look("dark", style: .dark, contrast: .normal), Look("dark-high", style: .dark, contrast: .high),
        ]
        for look in dark {
            for (name, color) in [("primary", RecapColor.textPrimary), ("secondary", RecapColor.textSecondary)] {
                let value = ratio(color, on: RecapColor.stage, look.traits)
                #expect(value >= 4.5, "\(name) on the stage in \(look.name): \(value)")
            }
        }
    }

    @Test func chipWordsPassOnTheirOwnFill() {
        for look in Self.looks {
            for kind in StatusChip.Kind.allCases {
                let value = ratio(kind.textColor, on: RecapColor.groupedSurface, wash: RecapColor.chipFill(for: kind.tint), look.traits)
                #expect(value >= 4.5, "\(kind) chip in \(look.name): \(value)")
            }
        }
    }

    @Test func recordGlyphPassesAsAGraphic() {
        for look in Self.looks {
            let value = ratio(.white, on: RecapColor.recording, look.traits)
            #expect(value >= 3, "record glyph in \(look.name): \(value)")
        }
    }

    @Test func bannerPrimaryButtonLabelPassesOnTheSolidFill() {
        for look in Self.looks {
            let fill = RecapGlassFill.solid(tint: RecapColor.accent)
            let value = ratio(RecapColor.textPrimary, on: fill, look.traits)
            #expect(value >= 4.5, "banner primary button on solid fill in \(look.name): \(value)")
        }
    }
}
