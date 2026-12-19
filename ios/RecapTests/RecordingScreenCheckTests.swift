import SwiftUI
import Testing
@testable import Recap

/// Screen checks for the recording screen in light, dark and the largest text size (accessibility5).
@MainActor
struct RecordingScreenCheckTests {
    private struct Host: View {
        @Namespace private var namespace
        @State private var hint = LanguageHint.pl
        let state: RecordingStore.State

        var body: some View {
            // The real content, without the scroll view and timeline that ImageRenderer does not draw.
            RecordingContent(
                current: RecordingScreenModel(state: state, elapsed: 3605, languageHint: hint, error: nil, recoveredCount: 0),
                level: { 0.6 }, languageHint: $hint, namespace: namespace, matchesGeometry: true,
                onPause: {}, onResume: {}, onStop: {})
                .background(RecapColor.surface)
        }
    }

    private func check(_ name: String, _ state: RecordingStore.State) {
        let problems = ScreenCheck.problems(name: name, view: Host(state: state))
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test func recording() { check("Recording", .recording) }
    @Test func paused() { check("Paused", .paused) }
    @Test func interruptedShowsTheBanner() { check("Interrupted", .interrupted) }
    @Test func finishing() { check("Finishing", .finishing) }
}
