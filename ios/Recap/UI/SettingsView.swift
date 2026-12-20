import SwiftUI

/// Settings, a sheet from the meeting list. The logic is `SettingsModel`.
struct SettingsView: View {
    @State private var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    /// Developer builds only: the device spike's Diagnostics screen.
    var diagnosticsStore: RecordingStore?
    @State private var showDiagnostics = false
    #endif

    #if DEBUG
    init(model: SettingsModel, diagnosticsStore: RecordingStore? = nil) {
        _model = State(initialValue: model)
        self.diagnosticsStore = diagnosticsStore
    }
    #else
    init(model: SettingsModel) {
        _model = State(initialValue: model)
    }
    #endif

    var body: some View {
        NavigationStack {
            SettingsForm(
                model: model,
                onShowFirstRun: {
                    model.requestReplay()
                    dismiss()
                },
                onDiagnostics: diagnosticsAction)
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                            .accessibilityLabel("Close Settings")
                    }
                }
                #if DEBUG
                .navigationDestination(isPresented: $showDiagnostics) {
                    if let diagnosticsStore { DiagnosticsView(store: diagnosticsStore) }
                }
                #endif
        }
        .onAppear { Analytics.track("screen_viewed", ["screen": "settings"]) }
    }

    private var diagnosticsAction: (() -> Void)? {
        #if DEBUG
        model.showsDiagnostics && diagnosticsStore != nil ? { showDiagnostics = true } : nil
        #else
        nil
        #endif
    }
}

/// The rows. A separate view so screen checks can render it without a navigation container.
struct SettingsForm: View {
    var model: SettingsModel
    var onShowFirstRun: () -> Void = {}
    /// `nil` hides the developer row.
    var onDiagnostics: (() -> Void)?

    var body: some View {
        List { SettingsRows(model: model, onShowFirstRun: onShowFirstRun, onDiagnostics: onDiagnostics) }
            .scrollContentBackground(.hidden)
            .background(RecapColor.groupedSurface)
    }
}

/// The sections, apart from the `List` that hosts them, so screen checks can render them (`ImageRenderer` skips lists).
struct SettingsRows: View {
    var model: SettingsModel
    var onShowFirstRun: () -> Void = {}
    var onDiagnostics: (() -> Void)?
    @Environment(OneDriveFolderModel.self) private var folder: OneDriveFolderModel?

    var body: some View {
            Section("Recording") {
                Picker("Default meeting language", selection: Binding(
                    get: { model.languageHint }, set: { model.setLanguageHint($0) })
                ) {
                    ForEach(LanguageHint.allCases, id: \.self) { hint in
                        Text(LanguagePill.name(hint)).tag(hint)
                    }
                }
                .accessibilityLabel("Default meeting language")
                .sensoryFeedback(.selection, trigger: model.languageHint)
            }
            if let folder { OneDriveSettingsSection(folder: folder) }
            Section {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Toggle("Share anonymous usage counts", isOn: Binding(
                        get: { model.shareUsageCounts }, set: { model.setShareUsageCounts($0) }))
                        .accessibilityLabel("Share anonymous usage counts")
                    Text("Counts only, never audio, titles or names")
                        .font(.footnote)
                        .foregroundStyle(RecapColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Privacy")
            }
            Section("About") {
                Text(model.versionText)
                    .accessibilityLabel(model.versionText)
            }
            Section("Help") {
                Button("Show first-run again", action: onShowFirstRun)
            }
            if let onDiagnostics {
                Section("Developer") {
                    Button("Diagnostics", action: onDiagnostics)
                        .accessibilityLabel("Diagnostics")
                }
            }
    }
}
