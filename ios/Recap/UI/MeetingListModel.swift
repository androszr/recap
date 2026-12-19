import Foundation
import Observation

/// The seam between the list and the stored meetings, so tests can use a fake.
@MainActor
protocol MeetingStoring: AnyObject {
    var entries: [StoredMeeting] { get }
    func delete(id: UUID) throws
}

extension MeetingLibrary: MeetingStoring {
    var entries: [StoredMeeting] { meetings }

    func delete(id: UUID) throws {
        guard let meeting = meetings.first(where: { $0.meta.id == id }) else { return }
        try delete(meeting)
    }
}

/// What the list reads from the hand-off, so tests can use a fake. `HandoffCoordinator` is the real one.
@MainActor
protocol HandoffReading: AnyObject {
    var entries: [QueueEntry] { get }
    var pause: HandoffCoordinator.PauseReason? { get }
    func entry(for folder: String) -> QueueEntry?
    func retry(folder: String?)
}

extension HandoffCoordinator: HandoffReading {}

/// One line of the list, and everything the meeting screen shows about the same meeting.
struct MeetingRow: Equatable, Identifiable {
    enum Chip: Equatable { case recorded, recovered }

    let id: UUID
    let title: String
    let startText: String
    let dateText: String
    let duration: Int
    let languageHint: LanguageHint
    let chip: Chip
    let audioURL: URL
    let gaps: [MeetingGap]
    /// The meeting's folder name, the key of its hand-off entry.
    var folderName = ""
    /// Where the meeting is on its way to OneDrive.
    var handoff: HandoffStatus = .savedOnPhone

    var statusKind: StatusChip.Kind { chip == .recovered ? .recovered : .recorded }

    /// "Meeting 09:05, 10:05, Polish, Recorded, Saved on phone" read as one element.
    var accessibilitySummary: String {
        "\(title), \(startText), \(DurationFormat.spoken(seconds: duration)), \(LanguagePill.name(languageHint)), \(statusKind.title), \(handoff.title)"
    }

    /// "Paused at 12:04 for 1:30 — call or alarm", offsets into the recording.
    static func gapLine(_ gap: MeetingGap) -> String {
        let reason: String
        switch gap.reason {
        case .interruption: reason = "call or alarm"
        case .routeChange: reason = "headphones changed"
        case .crash: reason = "app closed"
        default: reason = "paused"
        }
        let start = DurationFormat.string(seconds: Int(gap.startS))
        let length = DurationFormat.string(seconds: Int(max(gap.endS - gap.startS, 0)))
        return "Paused at \(start) for \(length) — \(reason)"
    }
}

struct DaySection: Equatable, Identifiable {
    let day: Date
    let title: String
    let rows: [MeetingRow]
    var id: Date { day }
}

@MainActor @Observable
final class MeetingListModel {
    enum Source: String { case list, detail }

    /// The one sentence both delete dialogs show.
    static let deleteConfirmation = "Removes it from this iPhone; the copy in OneDrive stays"

    @ObservationIgnored private let store: any MeetingStoring
    @ObservationIgnored private let handoff: (any HandoffReading)?
    @ObservationIgnored private let folderChosen: () -> Bool
    @ObservationIgnored private let folderLost: () -> Bool
    @ObservationIgnored private var dismissed: AttentionBanner?
    @ObservationIgnored private let route: HandoffPolicy.Route
    @ObservationIgnored private let reportsUploadStatus: Bool
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    /// The meetings pushed on the stack. In memory only.
    var path: [UUID] = []
    private(set) var pendingDelete: UUID?
    private(set) var deleteFailed = false
    /// Bumped when the person presses OK, so a view reading `banner` refreshes.
    private(set) var dismissals = 0

    init(
        store: any MeetingStoring,
        handoff: (any HandoffReading)? = nil,
        folderChosen: @escaping () -> Bool = { true },
        folderLost: @escaping () -> Bool = { false },
        route: HandoffPolicy.Route = HandoffPolicy.mainRoute,
        reportsUploadStatus: Bool = HandoffPolicy.reportsUploadStatus,
        calendar: Calendar = .current,
        now: @escaping () -> Date = { .now }
    ) {
        self.store = store
        self.handoff = handoff
        self.folderChosen = folderChosen
        self.folderLost = folderLost
        self.route = route
        self.reportsUploadStatus = reportsUploadStatus
        self.calendar = calendar
        self.now = now
    }

    var sections: [DaySection] {
        Self.group(store.entries, calendar: calendar, now: now()).map { section in
            DaySection(day: section.day, title: section.title, rows: section.rows.map(withHandoff))
        }
    }

    func row(for id: UUID) -> MeetingRow? {
        store.entries.first { $0.meta.id == id }.map { withHandoff(Self.row($0, calendar: calendar)) }
    }

    // MARK: Hand-off status and banner

    private func withHandoff(_ row: MeetingRow) -> MeetingRow {
        var row = row
        row.handoff = chip(for: row.folderName)
        return row
    }

    /// Where one meeting is: read from the hand-off queue, one of four states.
    func chip(for folder: String) -> HandoffStatus {
        HandoffStatus.make(
            entry: handoff?.entry(for: folder), pausedReason: handoff?.pause, targetStatus: nil,
            reportsUploadStatus: reportsUploadStatus, mainRoute: route)
    }

    /// Tapping a failed chip: try that meeting again at once.
    func retry(folder: String) { handoff?.retry(folder: folder) }

    /// "Try again" on a banner: every unfinished meeting.
    func retryAll() { handoff?.retry(folder: nil) }

    private var bannerInput: BannerInput {
        let entries = handoff?.entries ?? []
        let waiting = store.entries.filter { handoff?.entry(for: $0.folder.lastPathComponent)?.isComplete != true }.count
        let oldest = entries.filter { $0.isComplete && $0.uploadedAt == nil }.compactMap(\.handedOffAt).min()
        return BannerInput(
            folderChosen: folderChosen(), meetingsWaiting: waiting, pausedReason: handoff?.pause,
            oldestHandedOverNotUploaded: oldest, reportsUploadStatus: reportsUploadStatus, mainRoute: route,
            now: now(), dismissed: dismissed,
            outOfSpace: entries.contains { !$0.isComplete && $0.lastError == .quota }, folderLost: folderLost())
    }

    /// At most one banner: what needs the person most, unless they pressed OK on that kind. A dismissal lasts only
    /// while its own kind keeps applying; once the condition clears or another kind takes over, it is forgotten.
    var banner: AttentionBanner? {
        _ = dismissals
        let candidate = AttentionBanner.candidate(bannerInput)
        if candidate != dismissed { dismissed = nil }
        return AttentionBanner.current(bannerInput)
    }

    /// OK: hides this kind until it clears or a different one shows.
    func dismissBanner() {
        dismissed = AttentionBanner.candidate(bannerInput)
        dismissals += 1
    }

    /// The meeting a failure banner's Send to OneDrive shares: the newest one not yet handed over, else the newest.
    func folderForBannerShare() -> URL? {
        let newestFirst = store.entries.sorted { $0.meta.startedAt > $1.meta.startedAt }
        let waiting = newestFirst.first {
            switch chip(for: $0.folder.lastPathComponent) {
            case .handedToOneDrive, .uploaded: false
            case .savedOnPhone, .failed: true
            }
        }
        return (waiting ?? newestFirst.first)?.folder
    }

    // MARK: Grouping

    /// Newest first; a meeting belongs to the day it started, in the calendar's time zone.
    static func group(_ meetings: [StoredMeeting], calendar: Calendar, now: Date) -> [DaySection] {
        let sorted = meetings.sorted { $0.meta.startedAt > $1.meta.startedAt }
        var sections: [DaySection] = []
        for meeting in sorted {
            let day = calendar.startOfDay(for: meeting.meta.startedAt)
            let row = row(meeting, calendar: calendar)
            if let last = sections.last, last.day == day {
                sections[sections.count - 1] = DaySection(day: day, title: last.title, rows: last.rows + [row])
            } else {
                sections.append(DaySection(day: day, title: title(for: day, calendar: calendar, now: now), rows: [row]))
            }
        }
        return sections
    }

    static func title(for day: Date, calendar: Calendar, now: Date) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        var style = Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
        if !calendar.isDate(day, equalTo: now, toGranularity: .year) { style = style.year() }
        style.calendar = calendar
        return day.formatted(style)
    }

    static func row(_ meeting: StoredMeeting, calendar: Calendar) -> MeetingRow {
        let meta = meeting.meta
        var dateStyle = Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide).day().month(.wide).year()
        dateStyle.calendar = calendar
        return MeetingRow(
            id: meta.id,
            title: meta.title,
            startText: ClockTimeFormat.string(meta.startedAt, timeZone: calendar.timeZone),
            dateText: meta.startedAt.formatted(dateStyle),
            duration: Int(max(meta.durationS, 0)),
            languageHint: meta.languageHint,
            chip: meta.recovered ? .recovered : .recorded,
            audioURL: meeting.folder.appending(path: MeetingFolder.audioFile),
            gaps: meta.gaps,
            folderName: meeting.folder.lastPathComponent)
    }

    // MARK: Deep link

    /// Opens a meeting this phone knows; an unknown id, or any other route, changes nothing.
    func open(route: AppRoute) {
        guard case .meeting(let id) = route, store.entries.contains(where: { $0.meta.id == id }) else { return }
        path = [id]
    }

    // MARK: Delete

    func requestDelete(_ id: UUID) {
        deleteFailed = false
        pendingDelete = id
    }

    func cancelDelete() { pendingDelete = nil }

    func dismissDeleteError() { deleteFailed = false }

    /// Pops the open meeting first so the screen never draws a missing folder, then deletes.
    func confirmDelete(source: Source) {
        guard let id = pendingDelete else { return }
        pendingDelete = nil
        path.removeAll { $0 == id }
        do {
            try store.delete(id: id)
            Analytics.track("meeting_deleted")
        } catch {
            deleteFailed = true
        }
    }
}
