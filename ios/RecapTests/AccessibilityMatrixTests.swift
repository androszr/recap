import SwiftUI
import Testing
@testable import Recap

/// Every screen the audits cover, rendered in light and dark at the default and the largest text size
/// (.large and .accessibility5) at 393 pt. Names match the UI tests' fixtures. The developer-only debug screen is left out.
/// `ImageRenderer` cannot draw UIKit-backed lists, scroll views or navigation, so each screen is rendered as the
/// views it is made of, as the other screen checks do.
@MainActor
struct AccessibilityMatrixTests {
    private struct Host<Content: View>: View {
        @Namespace private var namespace
        @State private var hint = LanguageHint.pl
        let content: (Namespace.ID, Binding<LanguageHint>) -> Content
        var body: some View { content(namespace, $hint).background(RecapColor.surface) }
    }

    private func row(_ title: String, chip: MeetingRow.Chip = .recorded, handoff: HandoffStatus = .savedOnPhone) -> MeetingRow {
        var row = MeetingRow(
            id: UUID(), title: title, startText: "09:05", dateText: "Saturday, December 19, 2026", duration: 2820,
            languageHint: .pl, chip: chip, audioURL: URL(filePath: "/tmp/recap-check/audio.m4a"),
            gaps: [MeetingGap(startS: 724, endS: 814, reason: .interruption)])
        row.handoff = handoff
        return row
    }

    private func recording(_ state: RecordingStore.State) -> some View {
        Host { namespace, hint in
            RecordingContent(
                current: RecordingScreenModel(state: state, elapsed: 725, languageHint: hint.wrappedValue, error: nil, recoveredCount: 0),
                level: { 0.5 }, languageHint: hint, namespace: namespace, matchesGeometry: false,
                onPause: {}, onResume: {}, onStop: {})
        }
    }

    private func onboarding(_ page: Int) -> some View {
        struct Permission: MicrophonePermissionProviding {
            var status: MicPermission { .undetermined }
            func request() async -> Bool { false }
        }
        let pages = OnboardingModel.pages(inserting: .oneDrive, beforeLast: OnboardingModel.defaultPages)
        let model = OnboardingModel(
            pages: pages, defaults: UserDefaults(suiteName: "a11y-matrix-\(UUID().uuidString)")!,
            permission: Permission(), track: { _, _ in })
        return OnboardingPageContent(page: pages[page - 1], model: model).background(RecapColor.groupedSurface)
    }

    private func check<V: View>(_ name: String, _ view: V) {
        let problems = ScreenCheck.problems(name: name, variants: ScreenCheck.standard, view: view)
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func list() {
        let screen = VStack(alignment: .leading, spacing: Space.l) {
            DaySectionHeader(title: "Today")
            MeetingRowView(row: row("Weekly sync"))
            MeetingRowView(row: row("Recovered call", chip: .recovered, handoff: .failed(.transient)))
            DaySectionHeader(title: "Yesterday")
            MeetingRowView(row: row("Standup", handoff: .handedToOneDrive))
        }
        .padding(Space.l)
        .background(RecapColor.groupedSurface)
        check("list", screen)
    }

    @Test func empty() {
        check("empty", ContentUnavailableView(
            "No meetings yet", systemImage: "waveform",
            description: Text("Your meetings will appear here — tap the red button to start"))
            .frame(height: 1200).background(RecapColor.groupedSurface))
    }

    @Test func record() {
        check("record", Host { namespace, hint in
            RecordEntryView(
                model: RecordingScreenModel(state: .idle, elapsed: 0, languageHint: hint.wrappedValue, error: nil, recoveredCount: 0),
                languageHint: hint, namespace: namespace, matchesGeometry: false, onRecord: {})
                .frame(height: 700)
        })
    }

    @Test func recordingScreen() { check("recording", recording(.recording)) }
    @Test func recordingInterrupted() { check("recording-interrupted", recording(.interrupted)) }

    @Test func detail() {
        check("detail", MeetingDetailContent(row: row("Weekly sync"), player: PlayerModel())
            .padding(.horizontal, Space.l).background(RecapColor.groupedSurface))
    }

    @Test func settings() {
        let model = SettingsModel(
            defaults: UserDefaults(suiteName: "a11y-matrix-settings-\(UUID().uuidString)")!,
            info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "1"])
        check("settings", VStack(alignment: .leading) { SettingsRows(model: model) })
    }

    @Test func onboardingPages() {
        for page in 1...UITestLaunch.onboardingPages { check("onboarding-\(page)", onboarding(page)) }
    }

    @Test func banner() {
        for banner in [AttentionBanner.noFolder, .unavailable, .quota] {
            check("banner \(banner)", AttentionBannerView(banner: banner).padding(Space.l).background(RecapColor.groupedSurface))
        }
    }
}
