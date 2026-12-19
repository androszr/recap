import Foundation
import Testing
@testable import Recap

@MainActor
struct MeetingLibraryTests {
    private let audio = MeetingFixture.folder.appending(path: "audio.m4a")

    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func library(root: URL, zone: String = "UTC", center: NotificationCenter = NotificationCenter()) -> MeetingLibrary {
        MeetingLibrary(root: root, notificationCenter: center, calendar: calendar(zone))
    }

    private func save(_ root: URL, _ started: String) throws -> URL {
        let writer = MeetingFolderWriter(root: root, notificationCenter: NotificationCenter())
        return try writer.write(audio: audio, meta: sampleMeta(startedAt: MeetingFixture.utc(started)))
    }

    @Test func listsNewestFirst() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try save(root, "2026-12-18T09:00:00Z")
        _ = try save(root, "2026-12-19T09:00:00Z")
        _ = try save(root, "2026-12-17T09:00:00Z")
        let library = library(root: root)
        library.reload()
        #expect(library.meetings.map(\.meta.startedAt) == [
            MeetingFixture.utc("2026-12-19T09:00:00Z"),
            MeetingFixture.utc("2026-12-18T09:00:00Z"),
            MeetingFixture.utc("2026-12-17T09:00:00Z"),
        ])
    }

    @Test func splitsAtLocalMidnight() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try save(root, "2026-12-18T23:50:00Z")
        _ = try save(root, "2026-12-19T00:10:00Z")
        let library = library(root: root)
        library.reload()
        #expect(library.days.count == 2)
        #expect(library.days.map(\.meetings.count) == [1, 1])
    }

    @Test func sameDateInAnotherTimeZoneIsOneDay() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try save(root, "2026-12-18T23:50:00Z")
        _ = try save(root, "2026-12-19T00:10:00Z")
        let library = library(root: root, zone: "Pacific/Auckland")
        library.reload()
        #expect(library.days.count == 1)
        #expect(library.days.first?.meetings.count == 2)
    }

    @Test func skipsFoldersWithoutDone() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try save(root, "2026-12-19T09:00:00Z")
        try FileManager.default.removeItem(at: folder.appending(path: "DONE.json"))
        let library = library(root: root)
        library.reload()
        #expect(library.meetings.isEmpty)
        #expect(FileManager.default.fileExists(atPath: folder.path()))
    }

    @Test func skipsFoldersWhoseMetaHasNoID() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try save(root, "2026-12-19T09:00:00Z")
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "meta.json"))) as? [String: Any])
        object.removeValue(forKey: "id")
        try JSONSerialization.data(withJSONObject: object).write(to: folder.appending(path: "meta.json"))
        let library = library(root: root)
        library.reload()
        #expect(library.meetings.isEmpty)
    }

    @Test func deleteRemovesTheFolderAndPostsOnce() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try save(root, "2026-12-19T09:00:00Z")
        let center = NotificationCenter()
        var received: [MeetingDeleted] = []
        let token = center.addObserver(forName: .meetingDeleted, object: nil, queue: nil) { note in
            if let value = MeetingDeleted(note) { received.append(value) }
        }
        defer { center.removeObserver(token) }
        let library = library(root: root, center: center)
        library.reload()
        try library.delete(try #require(library.meetings.first))
        #expect(!FileManager.default.fileExists(atPath: folder.path()))
        #expect(received == [MeetingDeleted(folder: folder)])
        #expect(library.meetings.isEmpty)
    }
}
