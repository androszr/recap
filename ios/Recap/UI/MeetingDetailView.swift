import SwiftUI

/// The meeting screen: what was recorded, a player, share and delete.
struct MeetingDetailView: View {
    let row: MeetingRow
    let model: MeetingListModel
    let isRecording: Bool
    let transition: MeetingTransition
    let namespace: Namespace.ID

    @State private var player = PlayerModel()
    @ScaledMetric(relativeTo: .largeTitle) private var scaledDiameter: CGFloat = Metric.recordButtonDiameter
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirmingDelete = false
    @State private var deleteTrigger = 0
    @State private var retryTrigger = 0
    @State private var shareRequest: ShareRequest?
    @State private var preparingShare = false

    /// The row as the hand-off sees it now, so the chip follows the queue while the screen is open.
    private var current: MeetingRow { model.row(for: row.id) ?? row }

    private func send(whole: Bool) {
        let folder = row.audioURL.deletingLastPathComponent()
        guard !preparingShare, shareRequest == nil else { return }
        preparingShare = true
        Task {
            shareRequest = await ShareRequest.make(folder: folder, whole: whole, source: .detail)
            preparingShare = false
        }
    }

    var body: some View {
        ScrollView {
            MeetingDetailContent(
                row: current, player: player,
                onDelete: { confirmingDelete = true },
                onRetry: {
                    retryTrigger += 1
                    model.retry(folder: row.folderName)
                },
                onSend: { send(whole: $0) },
                sendDisabled: preparingShare || shareRequest != nil, showsPlayer: false)
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.l)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The player stays pinned in the bottom third, above the record entry's clearance.
            SolidCard { MeetingPlayerView(player: player) }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
                .padding(.bottom, RecordDockMetrics.listClearance(
                    diameter: RecordButton.diameter(scaled: scaledDiameter), stacked: typeSize.isAccessibilitySize))
                .frame(maxWidth: .infinity)
                .background(RecapColor.groupedSurface)
        }
        .background(RecapColor.groupedSurface)
        .navigationTitle(row.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: row.audioURL) {
                    Label("Share audio", systemImage: "square.and.arrow.up")
                        .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
                }
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track("meeting_shared", ["what": "audio", "source": "detail"])
                })
                .accessibilityLabel("Share audio")
            }
        }
        .modifier(DetailTransition(transition: transition, id: row.id, namespace: namespace))
        .confirmationDialog("Delete this meeting?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                deleteTrigger += 1
                model.requestDelete(row.id)
                model.confirmDelete(source: .detail)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(MeetingListModel.deleteConfirmation)
        }
        .sensoryFeedback(.warning, trigger: deleteTrigger)
        .sensoryFeedback(.success, trigger: retryTrigger)
        .sheet(item: $shareRequest) { request in
            SystemShareSheet(request: request).presentationDetents([.medium, .large])
        }
        .onAppear {
            Analytics.track("screen_viewed", ["screen": "detail"])
            if let system = SystemAudioPlayer(url: row.audioURL) { player.load(system) }
            player.isBlocked = isRecording
        }
        .onChange(of: isRecording) { _, recording in player.isBlocked = recording }
        .onDisappear { player.stop() }
        .task(id: player.isPlaying) {
            // Ten times a second, only while playing.
            while player.isPlaying && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                player.tick()
            }
        }
    }
}

/// Zoom from the tapped row, or the system's plain slide.
private struct DetailTransition: ViewModifier {
    let transition: MeetingTransition
    let id: UUID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        switch transition {
        case .zoom: content.navigationTransition(.zoom(sourceID: id, in: namespace))
        case .standard: content.navigationTransition(.automatic)
        }
    }
}

/// Everything on the meeting screen below the navigation bar. Separate so screen checks can render it.
struct MeetingDetailContent: View {
    let row: MeetingRow
    let player: PlayerModel
    var onDelete: () -> Void = {}
    /// Tapping the chip while it says failed.
    var onRetry: () -> Void = {}
    /// Send to OneDrive: `true` for the whole meeting, `false` for the audio alone.
    var onSend: (Bool) -> Void = { _ in }
    /// True while a share is being prepared or shown, so a second tap cannot rebuild the same zip.
    var sendDisabled = false
    /// False when `MeetingDetailView` pins the player at the bottom instead.
    var showsPlayer = true

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            header
            if !row.gaps.isEmpty { SolidCard { gaps } }
            SolidCard {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("Your Mac will transcribe this").font(.recapHeadline)
                    Text("Once OneDrive finishes the upload.")
                        .font(.recapBody)
                        .foregroundStyle(RecapColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            // A solid card: the player's own buttons are the glass, never glass on glass.
            if showsPlayer { SolidCard { MeetingPlayerView(player: player) } }
            sendRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.l)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(row.title)
                .font(.recapTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("\(row.dateText), \(row.startText)")
                .font(.recapBody)
                .foregroundStyle(RecapColor.textSecondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.m) { facts }
                VStack(alignment: .leading, spacing: Space.s) { facts }
            }
        }
    }

    @ViewBuilder private var facts: some View {
        DurationText(seconds: row.duration, style: .row)
        PillLabel(hint: row.languageHint)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LanguagePill.accessibilityLabel(row.languageHint))
        StatusChip(kind: row.statusKind)
        handoffChip
    }

    /// The hand-off chip; while it says failed, one tap tries the hand-off again.
    @ViewBuilder private var handoffChip: some View {
        if row.handoff.isFailed {
            Button(action: onRetry) {
                StatusChip(kind: row.handoff.chipKind)
                    .frame(minHeight: Metric.minTapTarget)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.handoff.chipKind.accessibilityLabel)
            .accessibilityHint("Double-tap to retry")
            .accessibilityAddTraits(.isButton)
        } else {
            StatusChip(kind: row.handoff.chipKind)
        }
    }

    /// The screen's one tinted action, Send to OneDrive (the share sheet, so the meeting can be saved into
    /// bob-meetings by hand), beside a ••• menu with Send audio only and Delete. Both wait while a share is
    /// being prepared.
    private var sendRow: some View {
        GlassEffectContainer(spacing: Space.m) {
            HStack(spacing: Space.m) {
                Button { onSend(true) } label: {
                    Label("Send to OneDrive", systemImage: "square.and.arrow.up")
                        .font(.recapHeadline)
                        .frame(maxWidth: .infinity, minHeight: Metric.minTapTarget)
                }
                .recapGlassButton(prominent: true)
                .accessibilityLabel("Send to OneDrive")
                Menu {
                    Button { onSend(false) } label: { Label("Send audio only", systemImage: "waveform") }
                    Divider()
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete meeting", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("More: send audio only, delete")
            }
            .disabled(sendDisabled)
        }
    }

    private var gaps: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Pauses").font(.recapHeadline).accessibilityAddTraits(.isHeader)
            ForEach(Array(row.gaps.enumerated()), id: \.offset) { _, gap in
                Text(MeetingRow.gapLine(gap))
                    .font(.recapBody)
                    .foregroundStyle(RecapColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A plain, solid card on the grouped background: content stays solid, glass floats above it.
private struct SolidCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RecapColor.card, in: RoundedRectangle(cornerRadius: Radius.card))
    }
}

/// Scrubber, time labels and the glass control row.
struct MeetingPlayerView: View {
    let player: PlayerModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var backCount = 0
    @State private var forwardCount = 0

    private var total: TimeInterval { max(player.duration, 1) }

    var body: some View {
        VStack(spacing: Space.m) {
            Slider(
                value: Binding(get: { player.displayTime }, set: { player.scrub(to: $0) }),
                in: 0...total
            ) { editing in
                if editing { player.beginScrub() } else { player.endScrub() }
            }
            .disabled(!player.isEnabled)
            .accessibilityLabel("Position")
            .accessibilityValue("\(DurationFormat.spoken(seconds: Int(player.displayTime))) of \(DurationFormat.spoken(seconds: Int(player.duration)))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: player.skip(by: 15)
                case .decrement: player.skip(by: -15)
                @unknown default: break
                }
            }

            HStack {
                DurationText(seconds: Int(player.displayTime), style: .row)
                Spacer()
                DurationText(seconds: Int(max(player.duration - player.displayTime, 0)), style: .row)
            }
            .foregroundStyle(RecapColor.textSecondary)
            .accessibilityHidden(true)

            GlassEffectContainer(spacing: Space.m) {
                let layout = ReflowPolicy.layout(for: typeSize).container(spacing: Space.m, alignment: .center)
                layout { controls }
            }

            if player.isBlocked {
                Text("Playback is off while recording")
                    .font(.recapCaption)
                    .foregroundStyle(RecapColor.textSecondary)
            }
        }
        .sensoryFeedback(.impact, trigger: backCount)
        .sensoryFeedback(.impact, trigger: forwardCount)
        .sensoryFeedback(.impact(weight: .light), trigger: player.speed)
        .sensoryFeedback(.selection, trigger: player.scrubEnds)
    }

    @ViewBuilder private var controls: some View {
        Button {
            backCount += 1
            player.skip(by: -15)
        } label: {
            Image(systemName: "gobackward.15")
                .symbolEffect(.bounce, value: reduceMotion ? 0 : backCount)
                .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
        }
        .buttonStyle(.glass)
        .disabled(!player.isEnabled)
        .accessibilityLabel("Back 15 seconds")
        .accessibilityShowsLargeContentViewer { Label("Back 15 seconds", systemImage: "gobackward.15") }

        Button {
            player.toggle()
        } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .contentTransition(.symbolEffect(.replace))
                .font(.title2)
                .foregroundStyle(player.canPlay ? RecapColor.accent : RecapColor.textSecondary)
                .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
        }
        // Plain glass with a green symbol: Send to OneDrive is the screen's one tinted action.
        .buttonStyle(.glass)
        .disabled(!player.canPlay)
        .accessibilityIdentifier(AccessibilityID.playButton)
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

        Button {
            forwardCount += 1
            player.skip(by: 15)
        } label: {
            Image(systemName: "goforward.15")
                .symbolEffect(.bounce, value: reduceMotion ? 0 : forwardCount)
                .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
        }
        .buttonStyle(.glass)
        .disabled(!player.isEnabled)
        .accessibilityLabel("Forward 15 seconds")
        .accessibilityShowsLargeContentViewer { Label("Forward 15 seconds", systemImage: "goforward.15") }

        Button {
            player.cycleSpeed()
        } label: {
            Text(player.speed.label)
                .font(.recapHeadline.monospacedDigit())
                .contentTransition(.numericText())
                .frame(minWidth: Metric.minTapTarget, minHeight: Metric.minTapTarget)
        }
        .buttonStyle(.glass)
        .disabled(!player.isEnabled)
        .accessibilityLabel("Speed")
        .accessibilityValue(player.speed.spoken)
    }
}
