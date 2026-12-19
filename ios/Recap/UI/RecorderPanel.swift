import SwiftUI

/// Temporary recorder controls; route step 08 replaces them with the designed screens. Layout only.
struct RecorderPanel: View {
    let store: RecordingStore

    var body: some View {
        VStack(spacing: 12) {
            if let error = store.error {
                Text(error.message)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }

            HStack {
                Text(stateText)
                    .font(.headline)
                Spacer()
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Text(Duration.seconds(Int(store.elapsed(at: context.date))), format: .time(pattern: .hourMinuteSecond))
                        .monospacedDigit()
                        .font(.title2)
                }
            }

            ProgressView(value: store.level)
                .accessibilityLabel("Sound level")

            Picker("Language", selection: Binding(get: { store.languageHint }, set: { store.setLanguageHint($0) })) {
                Text("Polish").tag(LanguageHint.pl)
                Text("English").tag(LanguageHint.en)
                Text("Mixed").tag(LanguageHint.mixed)
            }
            .pickerStyle(.segmented)
            .disabled(store.state == .finishing)

            HStack {
                Button("Record") { Task { await store.start() } }
                    .disabled(!store.canRecord)
                if store.canResume {
                    Button("Resume") { Task { await store.resume() } }
                } else {
                    Button("Pause") { Task { await store.pause() } }
                        .disabled(!store.canPause)
                }
                Button("Stop", role: .destructive) { Task { await store.stop(reason: .user) } }
                    .disabled(!store.canStop)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .background(.regularMaterial)
    }

    private var stateText: String {
        switch store.state {
        case .idle: "Ready"
        case .starting: "Starting"
        case .recording: "Recording"
        case .paused: "Paused"
        case .interrupted: "Paused by a call"
        case .finishing: "Saving"
        }
    }
}
