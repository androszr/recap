import SwiftUI

/// The placeholder home: replaced by the meeting list in a later step.
struct HomePlaceholderView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No meetings yet",
                systemImage: "waveform",
                description: Text("Recordings you make will appear here.")
            )
            .accessibilityLabel("No meetings yet. Recordings you make will appear here.")
            .navigationTitle(Bundle.main.displayName)
        }
    }
}

#Preview {
    HomePlaceholderView()
}
