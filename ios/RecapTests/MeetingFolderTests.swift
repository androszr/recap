import Foundation
import Testing
@testable import Recap

struct MeetingFolderTests {
    private let id = UUID(uuidString: "ABCDEF12-3456-7890-ABCD-EF1234567890")!

    @Test func nameSortsByUTCTimeAndCarriesEightHex() {
        let date = MeetingFixture.utc("2026-12-19T09:05:03Z")
        #expect(MeetingFolder.name(startedAt: date, id: id) == "2026-12-19T09-05-03Z_abcdef12")
    }

    @Test(arguments: ["Pacific/Kiritimati", "Etc/GMT+12"])
    func nameIsUTCWhateverTheMeetingTimeZone(zone: String) throws {
        var meta = MeetingMeta(id: id, startedAt: MeetingFixture.utc("2026-12-19T09:05:03Z"), timeZone: TimeZone(identifier: zone)!)
        meta.title = "x"
        #expect(MeetingFolder.name(startedAt: meta.startedAt, id: meta.id) == "2026-12-19T09-05-03Z_abcdef12")
    }

    @Test func sameSecondMeetingsDoNotClash() {
        let date = MeetingFixture.utc("2026-12-19T09:05:03Z")
        #expect(MeetingFolder.name(startedAt: date, id: UUID()) != MeetingFolder.name(startedAt: date, id: UUID()))
    }

    @Test func phoneFilesHoldNoMacOwnedName() {
        #expect(MeetingFolder.phoneFiles.isDisjoint(with: MeetingFolder.macOwnedNames))
        #expect(MeetingFolder.phoneFiles == ["audio.m4a", "meta.json", "DONE.json"])
    }
}
