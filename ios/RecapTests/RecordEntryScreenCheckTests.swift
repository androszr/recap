import SwiftUI
import UIKit
import Testing
@testable import Recap

/// Screen checks for the home record area in light, dark and the largest text size (accessibility5).
@MainActor
struct RecordEntryScreenCheckTests {
    private struct Host: View {
        @Namespace private var namespace
        @State private var hint = LanguageHint.pl
        let error: RecordingError?
        let recovered: Int
        let lowSpace: Bool

        var body: some View {
            RecordEntryView(
                model: RecordingScreenModel(
                    state: .idle, elapsed: 0, languageHint: hint, error: error,
                    recoveredCount: recovered, lowSpaceStopped: lowSpace),
                languageHint: $hint, namespace: namespace, matchesGeometry: true, onRecord: {})
        }
    }

    private func check(_ name: String, error: RecordingError? = nil, recovered: Int = 0, lowSpace: Bool = false) {
        let problems = ScreenCheck.problems(name: name, view: Host(error: error, recovered: recovered, lowSpace: lowSpace))
        #expect(problems.isEmpty, "\(problems)")
    }

    /// A fixed-height host once hid truncation. Rendered at its natural height, the banner must be at least
    /// as tall as its own text measured at the same text size, so the message is never cut off.
    @Test func bannerTextIsNeverTruncated() {
        let banner = RecordingScreenModel.Banner.micDenied
        for variant in ScreenCheck.standard {
            let rendered = ScreenCheck.render(
                Host(error: .permissionDenied, recovered: 0, lowSpace: false), variant: variant)
            let category: UIContentSizeCategory = variant.dynamicTypeSize == .accessibility5 ? .accessibilityExtraExtraExtraLarge : .large
            let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
            let textWidth = ScreenCheck.defaultWidth - 2 * (Space.l + Space.l) // screen padding plus card padding
            let measured = (banner.text as NSString).boundingRect(
                with: CGSize(width: textWidth - 40, height: .greatestFiniteMagnitude),
                options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil).height
            #expect(rendered.size.height >= measured + 2 * Space.l, "\(variant.name): \(rendered.size.height) < \(measured)")
        }
    }

    @Test func entryIdle() { check("Entry idle") }
    @Test func entryRecoveredBanner() { check("Entry recovered", recovered: 1) }
    @Test func entryNoSpaceBanner() { check("Entry no space", error: .noSpace) }
    @Test func entryMicDenied() { check("Entry mic denied", error: .permissionDenied) }
}
