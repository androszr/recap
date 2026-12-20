import SwiftUI
import Testing
@testable import Recap

@MainActor
private final class FakeHandoff: HandoffReading {
    var entries: [QueueEntry] = []
    var pause: HandoffCoordinator.PauseReason?
    private(set) var retried: [String?] = []

    func entry(for folder: String) -> QueueEntry? { entries.first { $0.folder == folder } }
    func retry(folder: String?) { retried.append(folder) }
}

@MainActor
private final class OneStore: MeetingStoring {
    var entries: [StoredMeeting]
    init(_ entries: [StoredMeeting]) { self.entries = entries }
    func delete(id: UUID) throws {}
}

/// Screen checks for the list rows with their hand-off chips and banner (what `MeetingListView` stacks, since
/// `ImageRenderer` cannot draw a `List`), and for `MeetingDetailView`'s content with a failed chip and Send to OneDrive.
/// Also the model that feeds both: the right chip and the right banner for each hand-off situation.
@MainActor
struct HandoffScreenTests {
    private func row(_ title: String, handoff: HandoffStatus) -> MeetingRow {
        MeetingRow(
            id: UUID(), title: title, startText: "09:05", dateText: "Saturday, December 19, 2026", duration: 3605,
            languageHint: .pl, chip: .recorded, audioURL: URL(filePath: "/tmp/recap-check/audio.m4a"), gaps: [],
            folderName: "x", handoff: handoff)
    }

    private struct ListWithBanner: View {
        let rows: [MeetingRow]
        let banner: AttentionBanner?
        var body: some View {
            VStack(alignment: .leading, spacing: Space.l) {
                if let banner { AttentionBannerView(banner: banner) }
                DaySectionHeader(title: "Today")
                ForEach(rows) { MeetingRowView(row: $0) }
            }
            .padding(Space.l)
            .background(RecapColor.groupedSurface)
        }
    }

    @Test func meetingListViewRowsWithLabelsAndABanner() {
        let rows = [
            row("Weekly sync", handoff: .savedOnPhone),
            row("Planning", handoff: .handedToOneDrive),
            row("Customer call", handoff: .failed(.unavailable)),
        ]
        for banner in [AttentionBanner.unavailable, .noFolder, .blockedByPolicy, .quota] {
            let problems = ScreenCheck.problems(name: "MeetingListView \(banner)", view: ListWithBanner(rows: rows, banner: banner))
            #expect(problems.isEmpty, "\(problems)")
        }
        let none = ScreenCheck.problems(name: "MeetingListView no banner", view: ListWithBanner(rows: rows, banner: nil))
        #expect(none.isEmpty, "\(none)")
    }

    @Test func meetingDetailViewContentWithAFailedChipAndSendToOneDrive() {
        for status in [HandoffStatus.failed(.unavailable), .savedOnPhone, .uploaded] {
            let view = MeetingDetailContent(row: row("Weekly sync", handoff: status), player: PlayerModel())
                .padding(.horizontal, Space.l)
                .background(RecapColor.groupedSurface)
            let problems = ScreenCheck.problems(name: "MeetingDetailView \(status)", view: view)
            #expect(problems.isEmpty, "\(problems)")
        }
    }

    // MARK: The model behind them

    private func meeting(_ started: String) -> StoredMeeting {
        let id = UUID()
        var meta = MeetingMeta(id: id, startedAt: MeetingFixture.utc(started), durationS: 600, recovered: false, timeZone: .gmt)
        meta.title = "Meeting"
        return StoredMeeting(
            folder: URL(filePath: "/tmp/recap-test").appending(path: MeetingFolder.name(startedAt: meta.startedAt, id: id)),
            meta: meta, manifest: DoneManifest(writtenAt: Date(timeIntervalSince1970: 0), files: []))
    }

    private func entry(_ meeting: StoredMeeting, copied: Bool, error: HandoffError? = nil, handedOffAt: Date? = nil) -> QueueEntry {
        QueueEntry(
            folder: meeting.folder.lastPathComponent, revision: 1,
            files: [QueueFile(name: "DONE.json", size: 1, sha256: "a", state: copied ? .copied : .queued)],
            nextAttemptAt: .distantPast, lastError: error, handedOffAt: handedOffAt)
    }

    @Test func theModelDerivesChipsAndOneBannerFromTheQueue() {
        let a = meeting("2026-12-19T09:00:01Z"), b = meeting("2026-12-19T09:00:02Z")
        let fake = FakeHandoff()
        fake.entries = [entry(a, copied: true), entry(b, copied: false, error: .unavailable)]
        fake.pause = .unavailable
        let model = MeetingListModel(
            store: OneStore([a, b]), handoff: fake, folderChosen: { true }, route: .folder, reportsUploadStatus: false)
        #expect(model.chip(for: a.folder.lastPathComponent) == .handedToOneDrive)
        #expect(model.chip(for: b.folder.lastPathComponent) == .failed(.unavailable))
        #expect(model.banner == .unavailable)
        // The failure banner shares the newest meeting not yet handed over.
        #expect(model.folderForBannerShare() == b.folder)

        model.dismissBanner()
        #expect(model.banner == nil)
        fake.pause = .blockedByPolicy
        #expect(model.banner == .blockedByPolicy)

        model.retry(folder: "x")
        model.retryAll()
        #expect(fake.retried == ["x", nil])
    }

    @Test func noFolderBannerNeedsAWaitingMeeting() {
        let a = meeting("2026-12-19T09:00:01Z")
        let withMeeting = MeetingListModel(store: OneStore([a]), handoff: FakeHandoff(), folderChosen: { false }, route: .folder)
        #expect(withMeeting.banner == .noFolder)
        let empty = MeetingListModel(store: OneStore([]), handoff: FakeHandoff(), folderChosen: { false }, route: .folder)
        #expect(empty.banner == nil)
    }

    @Test func aLostFolderWithWaitingMeetingsAsksToChooseAgain() {
        let a = meeting("2026-12-19T09:00:01Z")
        let model = MeetingListModel(store: OneStore([a]), handoff: FakeHandoff(), folderChosen: { true }, folderLost: { true }, route: .folder)
        #expect(model.banner == .folderLost)
        #expect(model.banner?.actions == [.chooseFolder])
    }

    @Test func aDismissalIsForgottenWhenItsConditionClears() {
        let a = meeting("2026-12-19T09:00:01Z")
        let fake = FakeHandoff()
        fake.entries = [entry(a, copied: false, error: .quota)]
        let model = MeetingListModel(store: OneStore([a]), handoff: fake, folderChosen: { true }, route: .folder)
        #expect(model.banner == .quota)
        model.dismissBanner()
        #expect(model.banner == nil)
        fake.entries = [entry(a, copied: false)]
        #expect(model.banner == nil)
        fake.entries = [entry(a, copied: false, error: .quota)]
        #expect(model.banner == .quota)
    }
}
