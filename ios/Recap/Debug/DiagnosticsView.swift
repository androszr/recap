#if DEBUG
import SwiftUI
import UIKit

/// The hidden test screen for the device spike. Logic lives in `AudioCheck` and `OneDriveSpike`.
struct DiagnosticsView: View {
    let store: RecordingStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var audio = AudioCheck()
    private let spike = OneDriveSpike.shared
    @State private var showPicker = false
    @State private var shareItem: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("Design") {
                    NavigationLink("Design gallery") { DesignGalleryView() }
                }

                Section("Audio check") {
                    if let rate = audio.recordingBitRate {
                        HStack {
                            Text("Recording \(rate / 1000) kbps")
                            Spacer()
                            Text(Duration.seconds(audio.elapsed), format: .time(pattern: .minuteSecond)).monospacedDigit()
                        }
                        .foregroundStyle(.red)
                        Button("Stop") { Task { await audio.stop() } }
                    } else {
                        Button("Record 64 kbps (1 min)") { Task { await audio.record(bitRate: 64_000, store: store) } }
                        Button("Record 96 kbps (1 min)") { Task { await audio.record(bitRate: 96_000, store: store) } }
                    }
                    Button("Play 64 kbps") { audio.play(bitRate: 64_000) }
                    Button("Play 96 kbps") { audio.play(bitRate: 96_000) }
                    if !audio.message.isEmpty { Text(audio.message).font(.footnote) }
                }

                Section("OneDrive folder test") {
                    LabeledContent("Folder", value: spike.folderName)
                    LabeledContent("Upload status", value: "\(spike.status)")
                    Button("Choose folder") { showPicker = true }
                    Button("Resolve") { spike.resolve() }
                    Button("Write 50 MB now") { spike.writeNow() }
                    Toggle("Arm 50 MB write after next stop", isOn: Binding(get: { spike.isArmed }, set: { spike.isArmed = $0 }))
                    Button("Share test") {
                        do { shareItem = try spike.makeShareItem() } catch { spike.note("Share test failed: \(error.localizedDescription)") }
                    }
                    Button("Clean up", role: .destructive) { spike.cleanUpNow() }
                }

                Section("Log") {
                    ForEach(Array(spike.log.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced())
                    }
                    Button("Copy log") { UIPasteboard.general.string = spike.log.joined(separator: "\n") }
                }
            }
            .navigationTitle("Diagnostics")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showPicker) { SpikeFolderPicker { spike.didPick($0) } }
            .sheet(item: Binding(get: { shareItem.map(ShareURL.init) }, set: { shareItem = $0?.url })) { item in
                ShareSheet(url: item.url)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { audio.sceneLeftForeground() }
            }
            .onAppear { spike.resolve() }
            // Closing the screen mid-check must not leave the Lock Screen card showing a recording that stopped.
            .onDisappear { audio.sceneLeftForeground() }
        }
    }
}

private struct ShareURL: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
