import SwiftUI

/// The placeholder home: replaced by the meeting list in a later step.
struct HomePlaceholderView: View {
    #if DEBUG
    /// Test builds only: the device spike's Diagnostics screen. Route step 10 moves it to Settings.
    var store: RecordingStore?
    @State private var showDiagnostics = false
    #endif

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No meetings yet",
                systemImage: "waveform",
                description: Text("Recordings you make will appear here.")
            )
            .accessibilityLabel("No meetings yet. Recordings you make will appear here.")
            .navigationTitle(Bundle.main.displayName)
            #if DEBUG
            .toolbar {
                if store != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Diagnostics", systemImage: "stethoscope") { showDiagnostics = true }
                    }
                }
            }
            .sheet(isPresented: $showDiagnostics) {
                if let store { DiagnosticsView(store: store) }
            }
            #endif
        }
    }
}

#Preview {
    HomePlaceholderView()
}
