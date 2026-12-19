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

    var statusKind: StatusChip.Kind { chip == .recovered ? .recovered : .recorded }

    /// "Meeting 09:05, 10:05, Polish, Recorded" read as one element.
    var accessibilitySummary: String {
        "\(title), \(startText), \(DurationFormat.spoken(seconds: duration)), \(LanguagePill.name(languageHint)), \(statusKind.title)"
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

    @ObservationIgnored private let store: any MeetingStoring
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    /// The meetings pushed on the stack. In memory only.
    var path: [UUID] = []
    private(set) var pendingDelete: UUID?
    private(set) var deleteFailed = false

    init(store: any MeetingStoring, calendar: Calendar = .current, now: @escaping () -> Date = { .now }) {
        self.store = store
        self.calendar = calendar
        self.now = now
    }

    var sections: [DaySection] { Self.group(store.entries, calendar: calendar, now: now()) }

    func row(for id: UUID) -> MeetingRow? {
        store.entries.first { $0.meta.id == id }.map { Self.row($0, calendar: calendar) }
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
            gaps: meta.gaps)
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
