import SwiftUI

/// One meeting in the list: title, then time, length, language and status. Reflows to a stack at large text sizes.
struct MeetingRowView: View {
    let row: MeetingRow

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(row.title)
                .font(.recapHeadline)
                .foregroundStyle(RecapColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.m) { details }
                VStack(alignment: .leading, spacing: Space.xs) { details }
            }
        }
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilitySummary)
    }

    @ViewBuilder private var details: some View {
        HStack(spacing: Space.xs) {
            Text(row.startText)
            Text("·").accessibilityHidden(true)
            DurationText(seconds: row.duration, style: .row)
        }
        .font(.recapBody)
        .foregroundStyle(RecapColor.textSecondary)
        HStack(spacing: Space.s) {
            Text(LanguagePill.short(row.languageHint))
                .font(.recapChip)
                .foregroundStyle(RecapColor.textSecondary)
            StatusChip(kind: row.statusKind)
        }
    }
}

struct DaySectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.recapHeadline)
            .foregroundStyle(RecapColor.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The meeting list. The record entry stays where route step 08 put it (RecordFlowView's overlay, bottom-centre);
/// the list leaves room under its last row for it.
struct MeetingListView: View {
    @Bindable var model: MeetingListModel
    let isRecording: Bool
    #if DEBUG
    /// Test builds only: the device spike's Diagnostics screen, reached from Settings.
    var diagnosticsStore: RecordingStore?
    #endif
    /// Told when the default language changes in Settings, so the next recording starts with it.
    var onDefaultLanguageChange: ((LanguageHint) -> Void)?
    @State private var settingsModel: SettingsModel?
    @State private var showSettings = false

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room for the record button and its glass under the last row.
    static let recordEntryClearance: CGFloat = 132

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                .navigationTitle("Meetings")
                .navigationDestination(for: UUID.self) { id in
                    if let row = model.row(for: id) {
                        MeetingDetailView(
                            row: row, model: model, isRecording: isRecording,
                            transition: MeetingTransition.choose(reduceMotion: reduceMotion), namespace: namespace)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            settingsModel = SettingsModel(onLanguageChange: onDefaultLanguageChange)
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .buttonStyle(.glass)
                        .accessibilityLabel("Settings")
                    }
                }
                .sheet(isPresented: $showSettings, onDismiss: { settingsModel?.commitPendingReplay() }) {
                    if let settings = settingsModel {
                    #if DEBUG
                    SettingsView(model: settings, diagnosticsStore: diagnosticsStore)
                    #else
                    SettingsView(model: settings)
                    #endif
                    }
                }
        }
        .confirmationDialog(
            "Delete this meeting?",
            isPresented: Binding(
                get: { model.pendingDelete != nil },
                set: { shown in
                    // Deferred so a tap on Delete is handled before the dismissal clears the request.
                    if !shown { Task { @MainActor in model.cancelDelete() } }
                }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { model.confirmDelete(source: .list) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete this meeting? It is removed from this iPhone.")
        }
        .alert("Couldn't delete this meeting", isPresented: Binding(
            get: { model.deleteFailed }, set: { if !$0 { model.dismissDeleteError() } })
        ) {
            Button("OK", role: .cancel) {}
        }
        .onAppear { Analytics.track("screen_viewed", ["screen": "list"]) }
    }

    @ViewBuilder private var content: some View {
        let sections = model.sections
        if sections.isEmpty {
            ContentUnavailableView(
                "No meetings yet",
                systemImage: "waveform",
                description: Text("Your meetings will appear here — tap the red button to start"))
        } else {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.rows) { row in
                            NavigationLink(value: row.id) {
                                MeetingRowView(row: row)
                            }
                            .matchedTransitionSource(id: row.id, in: namespace)
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                ShareLink(item: row.audioURL) {
                                    Label("Share audio", systemImage: "square.and.arrow.up")
                                }
                                .simultaneousGesture(TapGesture().onEnded {
                                    Analytics.track("meeting_shared", ["what": "audio", "source": "list"])
                                })
                                .tint(RecapColor.accent)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    model.requestDelete(row.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        DaySectionHeader(title: section.title)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: Self.recordEntryClearance) }
        }
    }
}
