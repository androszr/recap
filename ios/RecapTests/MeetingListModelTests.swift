import Foundation
import Testing
@testable import Recap

@MainActor
private final class FakeStore: MeetingStoring {
    var entries: [StoredMeeting]
    private(set) var deleted: [UUID] = []
    var failDelete = false

    init(_ entries: [StoredMeeting] = []) { self.entries = entries }

    func delete(id: UUID) throws {
        if failDelete { throw CocoaError(.fileWriteUnknown) }
        deleted.append(id)
        entries.removeAll { $0.meta.id == id }
    }
}

@MainActor
struct MeetingListModelTests {
    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func meeting(_ started: String, zone: TimeZone = .gmt, duration: TimeInterval = 600, recovered: Bool = false) -> StoredMeeting {
        let id = UUID()
        var meta = MeetingMeta(id: id, startedAt: MeetingFixture.utc(started), durationS: duration, recovered: recovered, timeZone: zone)
        meta.title = "Meeting \(started)"
        return StoredMeeting(
            folder: URL(filePath: "/tmp/recap-test/\(id.uuidString)"), meta: meta,
            manifest: DoneManifest(writtenAt: Date(timeIntervalSince1970: 0), files: []))
    }

    private func titles(_ meetings: [StoredMeeting], zone: String = "UTC", now: String = "2026-12-19T12:00:00Z") -> [String] {
        MeetingListModel.group(meetings, calendar: calendar(zone), now: MeetingFixture.utc(now)).map(\.title)
    }

    @Test func twoMeetingsOnOneDayShareASection() {
        let sections = MeetingListModel.group(
            [meeting("2026-12-19T08:00:00Z"), meeting("2026-12-19T10:00:00Z")],
            calendar: calendar("UTC"), now: MeetingFixture.utc("2026-12-19T12:00:00Z"))
        #expect(sections.count == 1)
        #expect(sections[0].rows.count == 2)
    }

    @Test func aMeetingPastMidnightSitsUnderItsStartDay() {
        let late = meeting("2026-12-18T23:50:00Z", duration: 3000)
        let sections = MeetingListModel.group([late], calendar: calendar("UTC"), now: MeetingFixture.utc("2026-12-19T12:00:00Z"))
        #expect(sections.map(\.title) == ["Yesterday"])
    }

    @Test func aMeetingAfterATimeZoneChangeMovesToTheRightDay() {
        // 00:30 on the 19th at UTC+01:00 is 18:30 on the 18th at UTC-05:00.
        let started = meeting("2026-12-18T23:30:00Z", zone: TimeZone(secondsFromGMT: 3600)!)
        let now = "2026-12-19T12:00:00Z"
        #expect(titles([started], zone: "UTC", now: now) == ["Yesterday"])
        #expect(titles([started], zone: "Europe/Warsaw", now: now) == ["Today"])
        #expect(titles([started], zone: "America/New_York", now: now) == ["Yesterday"])
        let sections = MeetingListModel.group([started], calendar: calendar("America/New_York"), now: MeetingFixture.utc(now))
        #expect(sections[0].rows[0].startText.contains("06:30") || sections[0].rows[0].startText.contains("18:30"))
    }

    @Test func daylightSavingChangeDayStaysOneDay() {
        // US clocks went forward on 2026-03-08: 06:59Z is 01:59 EST, 07:01Z is 03:01 EDT, one calendar day.
        let sections = MeetingListModel.group(
            [meeting("2026-03-08T06:59:00Z"), meeting("2026-03-08T07:01:00Z")],
            calendar: calendar("America/New_York"), now: MeetingFixture.utc("2026-03-08T20:00:00Z"))
        #expect(sections.count == 1)
        #expect(sections[0].title == "Today")
    }

    @Test func headersAreTodayYesterdayThenTheDate() {
        let result = titles([
            meeting("2026-12-19T09:00:00Z"), meeting("2026-12-18T09:00:00Z"),
            meeting("2026-12-10T09:00:00Z"), meeting("2025-06-01T09:00:00Z"),
        ])
        #expect(result[0] == "Today")
        #expect(result[1] == "Yesterday")
        #expect(result[2].contains("December") && result[2].contains("10") && !result[2].contains("2026"))
        #expect(result[3].contains("2025"))
    }

    @Test func newestFirstWithinAndAcrossSections() {
        let a = meeting("2026-12-19T08:00:00Z"), b = meeting("2026-12-19T10:00:00Z"), c = meeting("2026-12-18T10:00:00Z")
        let sections = MeetingListModel.group([a, c, b], calendar: calendar("UTC"), now: MeetingFixture.utc("2026-12-19T12:00:00Z"))
        #expect(sections.flatMap(\.rows).map(\.id) == [b.meta.id, a.meta.id, c.meta.id])
        #expect(sections.map(\.rows.count) == [2, 1])
    }

    @Test func recoveredMeetingsGetTheRecoveredChip() {
        let sections = MeetingListModel.group(
            [meeting("2026-12-19T08:00:00Z", recovered: true), meeting("2026-12-19T07:00:00Z")],
            calendar: calendar("UTC"), now: MeetingFixture.utc("2026-12-19T12:00:00Z"))
        #expect(sections[0].rows.map(\.chip) == [.recovered, .recorded])
    }

    @Test func rowCarriesTimeDurationAndAudio() {
        let item = meeting("2026-12-19T09:05:00Z", duration: 605)
        let row = MeetingListModel.row(item, calendar: calendar("UTC"))
        #expect(row.duration == 605)
        #expect(row.startText.contains(":05"))
        #expect(row.audioURL.lastPathComponent == "audio.m4a")
    }

    @Test func aLinkToAKnownMeetingOpensIt() {
        let known = meeting("2026-12-19T08:00:00Z")
        let model = MeetingListModel(store: FakeStore([known]), calendar: calendar("UTC"))
        model.open(route: .meeting(known.meta.id))
        #expect(model.path == [known.meta.id])
    }

    @Test func aRecordLinkReturnsToTheList() {
        let known = meeting("2026-12-19T08:00:00Z")
        let model = MeetingListModel(store: FakeStore([known]), calendar: calendar("UTC"))
        model.open(route: .meeting(known.meta.id))
        model.open(route: .record)
        #expect(model.path.isEmpty)
    }

    @Test func aLinkToAnUnknownMeetingLeavesTheList() {
        let model = MeetingListModel(store: FakeStore([meeting("2026-12-19T08:00:00Z")]), calendar: calendar("UTC"))
        model.open(route: .meeting(UUID()))
        model.open(route: .record)
        #expect(model.path.isEmpty)
    }

    @Test func cancellingADeleteKeepsTheMeeting() {
        let known = meeting("2026-12-19T08:00:00Z")
        let store = FakeStore([known])
        let model = MeetingListModel(store: store, calendar: calendar("UTC"))
        model.requestDelete(known.meta.id)
        #expect(model.pendingDelete == known.meta.id)
        model.cancelDelete()
        model.confirmDelete(source: .list)
        #expect(store.deleted.isEmpty)
        #expect(store.entries.count == 1)
    }

    @Test func confirmingDeletesOnceAndPopsTheOpenMeeting() {
        let known = meeting("2026-12-19T08:00:00Z")
        let store = FakeStore([known])
        let model = MeetingListModel(store: store, calendar: calendar("UTC"))
        model.open(route: .meeting(known.meta.id))
        model.requestDelete(known.meta.id)
        model.confirmDelete(source: .detail)
        model.confirmDelete(source: .detail)
        #expect(store.deleted == [known.meta.id])
        #expect(model.path.isEmpty)
        #expect(model.sections.isEmpty)
    }

    @Test func aFailedDeleteIsReported() {
        let known = meeting("2026-12-19T08:00:00Z")
        let store = FakeStore([known])
        store.failDelete = true
        let model = MeetingListModel(store: store, calendar: calendar("UTC"))
        model.requestDelete(known.meta.id)
        model.confirmDelete(source: .list)
        #expect(model.deleteFailed)
        #expect(store.entries.count == 1)
    }

    @Test func gapLinesNameTheReason() {
        let line = MeetingRow.gapLine(MeetingGap(startS: 724, endS: 814, reason: .interruption))
        #expect(line == "Paused at 12:04 for 01:30 — call or alarm")
        #expect(MeetingRow.gapLine(MeetingGap(startS: 1, endS: 2, reason: .routeChange)).hasSuffix("headphones changed"))
        #expect(MeetingRow.gapLine(MeetingGap(startS: 1, endS: 2, reason: .crash)).hasSuffix("app closed"))
    }

    @Test func reduceMotionChoosesThePlainSlide() {
        #expect(MeetingTransition.choose(reduceMotion: true) == .standard)
        #expect(MeetingTransition.choose(reduceMotion: false) == .zoom)
    }
}
