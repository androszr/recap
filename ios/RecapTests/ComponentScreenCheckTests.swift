import SwiftUI
import Testing
@testable import Recap

@MainActor
struct ComponentScreenCheckTests {
    private func check<V: View>(_ name: String, maxHeight: CGFloat? = nil, _ view: V) {
        let problems = ScreenCheck.problems(name: name, maxHeight: maxHeight, view: view)
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func recordButtonInEveryMode() {
        for mode in [RecordButton.Mode.idle, .recording, .paused] {
            check("RecordButton \(mode)", maxHeight: 140, RecordButton(mode: mode) {})
        }
    }

    @Test func waveform() {
        let fill = (0..<64).map { Float(abs(sin(Float($0) / 4))) }
        check("Waveform live", Waveform(level: 0.5, isLive: true, prefill: fill).padding())
        check("Waveform paused", Waveform(level: 0.5, isLive: false, prefill: fill).padding())
    }

    @Test func durationText() {
        check("DurationText 3599", DurationText(seconds: 3599))
        check("DurationText 3605", DurationText(seconds: 3605))
        check("DurationText row", DurationText(seconds: 605, style: .row))
    }

    @Test func languagePill() {
        for hint in LanguageHint.allCases {
            check("LanguagePill \(hint)", PillLabel(hint: hint))
        }
    }

    @Test func statusChips() {
        for kind in StatusChip.Kind.allCases {
            check("StatusChip \(kind)", StatusChip(kind: kind))
        }
    }
}
