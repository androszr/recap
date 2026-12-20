import SwiftUI

/// One meeting in the list: title, then time, length, language and status. Details flow like words in a
/// paragraph, so a label that does not fit beside the others moves down whole; from the first accessibility
/// size the time and the length stack too.
struct MeetingRowView: View {
    let row: MeetingRow

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let reflow = ReflowPolicy.layout(for: typeSize)
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(row.title)
                .font(.recapHeadline)
                .foregroundStyle(RecapColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            switch reflow {
            case .inline:
                FlowLayout(spacing: Space.s, lineSpacing: Space.xs) {
                    HStack(spacing: Space.xs) {
                        startTime
                        Text("·").accessibilityHidden(true)
                        duration
                    }
                    .fixedSize()
                    badges
                }
            case .stacked:
                VStack(alignment: .leading, spacing: Space.xs) {
                    startTime
                    duration
                    FlowLayout(spacing: Space.s, lineSpacing: Space.xs) { badges }
                }
            }
        }
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(AccessibilityID.meetingRow)
        .accessibilityLabel(row.accessibilitySummary)
    }

    private var startTime: some View {
        Text(row.startText)
            .font(.recapBody)
            .foregroundStyle(RecapColor.textSecondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var duration: some View {
        DurationText(seconds: row.duration, style: .row)
            .font(.recapBody)
            .foregroundStyle(RecapColor.textSecondary)
            .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder private var badges: some View {
        RowLanguageBadge(hint: row.languageHint)
        if row.chip == .recovered { StatusChip(kind: row.statusKind) }
        StatusChip(kind: row.handoff.chipKind)
    }
}

private struct RowLanguageBadge: View {
    let hint: LanguageHint

    var body: some View {
        Text(LanguagePill.short(hint))
            .font(.recapChip)
            .foregroundStyle(RecapColor.textSecondary)
            .padding(.horizontal, Space.s)
            .padding(.vertical, Space.xxs)
            .background(RecapColor.chipFill(for: RecapColor.textSecondary), in: Capsule())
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
    @State private var showPicker = false
    @State private var shareRequest: ShareRequest?
    @State private var audioShare: AudioShareRequest?
    @State private var preparingShare = false
    @Environment(OneDriveFolderModel.self) private var folderModel: OneDriveFolderModel?

    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ScaledMetric(relativeTo: .largeTitle) private var scaledDiameter: CGFloat = Metric.recordButtonDiameter
    @Environment(\.dynamicTypeSize) private var typeSize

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
                            // The bar draws its own glass and tap target on iOS 26; a second
                            // `.glass` style or frame here stacks a bubble inside the bar's own.
                            Image(systemName: "gearshape")
                        }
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
            Text(MeetingListModel.deleteConfirmation)
        }
        .alert("Couldn't delete this meeting", isPresented: Binding(
            get: { model.deleteFailed }, set: { if !$0 { model.dismissDeleteError() } })
        ) {
            Button("OK", role: .cancel) {}
        }
        .oneDriveFolderChooser(folder: folderModel ?? OneDriveFolderModel.inert(), source: .banner, showPicker: $showPicker)
        .sheet(item: $audioShare) { request in
            AudioShareSheet(url: request.url).presentationDetents([.medium, .large])
        }
        .sheet(item: $shareRequest) { request in
            SystemShareSheet(request: request).presentationDetents([.medium, .large])
        }
        .onAppear { Analytics.track("screen_viewed", ["screen": "list"]) }
    }

    @ViewBuilder private var bannerInset: some View {
        if let banner = model.banner {
            AttentionBannerView(banner: banner, onAction: { perform($0) })
                .disabled(preparingShare)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        }
    }

    private func perform(_ action: BannerAction) {
        switch action {
        case .chooseFolder: showPicker = true
        case .tryAgain: model.retryAll()
        case .ok: model.dismissBanner()
        case .sendToOneDrive:
            guard !preparingShare, shareRequest == nil, let folder = model.folderForBannerShare() else { return }
            preparingShare = true
            Task {
                shareRequest = await ShareRequest.make(folder: folder, whole: true, source: .banner)
                preparingShare = false
            }
        }
    }

    @ViewBuilder private var content: some View {
        listContent
            .safeAreaInset(edge: .top, spacing: 0) { bannerInset }
            .recapAnimation(.appear, value: model.banner)
    }

    @ViewBuilder private var listContent: some View {
        let sections = model.sections
        if sections.isEmpty {
            // Our own text styles rather than ContentUnavailableView, whose text the accessibility audit
            // reports as not following Dynamic Type.
            VStack(spacing: Space.m) {
                Image(systemName: "waveform")
                    .font(.largeTitle)
                    .foregroundStyle(RecapColor.textSecondary)
                    .accessibilityHidden(true)
                Text("No meetings yet")
                    .font(.recapTitle)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Press the red button when the meeting starts. Your recordings collect here, newest first.")
                    .font(.recapBody)
                    .foregroundStyle(RecapColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Space.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.rows) { row in
                            NavigationLink(value: row.id) {
                                MeetingRowView(row: row)
                            }
                            .matchedTransitionSource(id: row.id, in: namespace)
                            .accessibilityActions {
                                ForEach(MeetingRowAccessibility.actions(for: row), id: \.self) { action in
                                    switch action {
                                    case .share:
                                        Button("Share") {
                                            Analytics.track("meeting_shared", ["what": "audio", "source": "list"])
                                            audioShare = AudioShareRequest(url: row.audioURL)
                                        }
                                    case .delete:
                                        // The same confirmation as the swipe.
                                        Button("Delete") { model.requestDelete(row.id) }
                                    }
                                }
                            }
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
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: RecordDockMetrics.listClearance(
                diameter: RecordButton.diameter(scaled: scaledDiameter), stacked: typeSize.isAccessibilitySize)) }
        }
    }
}
