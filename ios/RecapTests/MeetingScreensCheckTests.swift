import SwiftUI
import Testing
@testable import Recap

/// Screen checks for the meeting list and the meeting screen in light, dark and the largest text size (.accessibility5).
/// `ImageRenderer` cannot draw a UIKit-backed `List` or `ScrollView`, so the list is rendered as the same row and
/// header views in a stack, and the meeting screen as its content.
@MainActor
struct MeetingScreensCheckTests {
    private func row(_ title: String, recovered: Bool = false, hint: LanguageHint = .pl, gaps: [MeetingGap] = []) -> MeetingRow {
        MeetingRow(
            id: UUID(), title: title, startText: "09:05", dateText: "Saturday, December 19, 2026", duration: 3605,
            languageHint: hint, chip: recovered ? .recovered : .recorded,
            audioURL: URL(filePath: "/tmp/recap-check/audio.m4a"), gaps: gaps)
    }

    private struct PopulatedList: View {
        let sections: [(String, [MeetingRow])]
        var body: some View {
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(sections, id: \.0) { title, rows in
                    DaySectionHeader(title: title)
                    ForEach(rows) { MeetingRowView(row: $0) }
                }
            }
            .padding(Space.l)
            .background(RecapColor.groupedSurface)
        }
    }

    /// Named in code: light and dark, each at the default size and at `.accessibility5`.
    private static let variants: [ScreenCheck.Variant] = [
        ScreenCheck.Variant(name: "light-large", colorScheme: .light, dynamicTypeSize: .large),
        ScreenCheck.Variant(name: "dark-large", colorScheme: .dark, dynamicTypeSize: .large),
        ScreenCheck.Variant(name: "light-accessibility5", colorScheme: .light, dynamicTypeSize: .accessibility5),
        ScreenCheck.Variant(name: "dark-accessibility5", colorScheme: .dark, dynamicTypeSize: .accessibility5),
    ]

    private func check<V: View>(_ name: String, _ view: V) {
        let problems = ScreenCheck.problems(name: name, variants: Self.variants, view: view)
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func listEmpty() {
        check("List empty", ContentUnavailableView(
            "No meetings yet", systemImage: "waveform",
            description: Text("Press the red button when the meeting starts. Your recordings collect here, newest first.")).frame(height: 1200)
            .background(RecapColor.groupedSurface))
    }

    @Test func listPopulated() {
        let sections: [(String, [MeetingRow])] = [
            ("Today", [row("Weekly sync with the whole team about the roadmap"), row("Recovered call", recovered: true, hint: .mixed)]),
            ("Yesterday", [row("Standup", hint: .en)]),
        ]
        check("List populated", PopulatedList(sections: sections))
    }

    @Test func detailWithTwoGaps() {
        let gaps = [MeetingGap(startS: 724, endS: 814, reason: .interruption), MeetingGap(startS: 1200, endS: 1260, reason: .routeChange)]
        let view = MeetingDetailContent(row: row("Weekly sync", gaps: gaps), player: PlayerModel())
            .padding(.horizontal, Space.l)
            .background(RecapColor.groupedSurface)
        check("Detail", view)
    }
}
