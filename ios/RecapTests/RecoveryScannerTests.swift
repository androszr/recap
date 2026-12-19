import Foundation
import Testing
@testable import Recap

@MainActor
private final class Rig {
    let root = FileManager.default.temporaryDirectory.appending(path: "recap-recovery-\(UUID().uuidString)", directoryHint: .isDirectory)
    var inProgress: URL { root.appending(path: "InProgress", directoryHint: .isDirectory) }
    var meetings: URL { root.appending(path: "Meetings", directoryHint: .isDirectory) }
    let startedAt = Date(timeIntervalSince1970: 1_800_000_000)

    func scanner() -> RecoveryScanner {
        RecoveryScanner(
            root: inProgress,
            writer: MeetingFolderWriter(root: meetings, notificationCenter: NotificationCenter()),
            track: { _, _ in }
        )
    }

    /// Writes real chunks of `seconds` each into `InProgress/<id>/`; returns the folder.
    @discardableResult
    func makeFolder(id: UUID, chunkSeconds: [Int], gaps: [MeetingGap] = [], session: Bool = true) throws -> URL {
        let folder = inProgress.appending(path: id.uuidString, directoryHint: .isDirectory)
        let writer = try ChunkWriter(
            directory: folder,
            session: SessionFile(id: id.uuidString, languageHint: .en, startedAt: startedAt, gaps: gaps)
        )
        for seconds in chunkSeconds {
            for _ in 0..<(seconds * 10) { try writer.append(FakeAudioCapture.makeBuffer(frames: 4_800)) }
            writer.closeChunk()
        }
        if !session { try FileManager.default.removeItem(at: folder.appending(path: "session.json")) }
        return folder
    }

    func touch(_ url: URL, secondsAfterStart: TimeInterval) throws {
        try FileManager.default.setAttributes([.modificationDate: startedAt.addingTimeInterval(secondsAfterStart)], ofItemAtPath: url.path)
    }

    func meetingFolders() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: meetings, includingPropertiesForKeys: nil)) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") }
    }

    func meta(_ folder: URL) throws -> MeetingMeta {
        try JSONDecoder().decode(MeetingMeta.self, from: Data(contentsOf: folder.appending(path: "meta.json")))
    }

    deinit { try? FileManager.default.removeItem(at: root) }
}

@MainActor
struct RecoveryScannerTests {
    @Test func truncatedLastChunkDropped() async throws {
        let rig = Rig()
        let id = UUID()
        let folder = try rig.makeFolder(id: id, chunkSeconds: [3])
        try Data([0, 1, 2, 3, 4]).write(to: folder.appending(path: "chunk-0002.m4a"))
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.count == 1)
        let meetingFolder = try #require(rig.meetingFolders().first)
        let meta = try rig.meta(meetingFolder)
        #expect(abs(meta.durationS - 3) <= 1)
        #expect(FileManager.default.fileExists(atPath: meetingFolder.appending(path: "DONE.json").path))
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func crashGapAppended() async throws {
        let rig = Rig()
        let id = UUID()
        let earlier = MeetingGap(startS: 5, endS: 9, reason: .interruption)
        let folder = try rig.makeFolder(id: id, chunkSeconds: [2, 2], gaps: [earlier])
        try rig.touch(folder.appending(path: "chunk-0001.m4a"), secondsAfterStart: 30)
        try rig.touch(folder.appending(path: "chunk-0002.m4a"), secondsAfterStart: 60)
        try rig.touch(folder.appending(path: "session.json"), secondsAfterStart: 75)
        _ = await rig.scanner().scan(excluding: [])
        let meta = try rig.meta(try #require(rig.meetingFolders().first))
        #expect(meta.gaps.count == 2)
        #expect(meta.gaps.first == earlier)
        let crash = try #require(meta.gaps.last)
        #expect(crash.reason == .crash)
        #expect(abs(crash.startS - 60) < 1)
        #expect(abs(crash.endS - 75) < 1)
        #expect(abs(meta.endedAt.timeIntervalSince(rig.startedAt) - 60) < 1)
    }

    @Test func recoveredFlagSet() async throws {
        let rig = Rig()
        let id = UUID()
        try rig.makeFolder(id: id, chunkSeconds: [2])
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.first?.id == id)
        let meta = try rig.meta(try #require(rig.meetingFolders().first))
        #expect(meta.recovered)
        #expect(meta.id == id)
        #expect(meta.languageHint == .en)
        #expect(abs(meta.startedAt.timeIntervalSince(rig.startedAt)) < 1)
    }

    @Test func emptyFolderDeleted() async throws {
        let rig = Rig()
        let empty = try rig.makeFolder(id: UUID(), chunkSeconds: [])
        let junk = try rig.makeFolder(id: UUID(), chunkSeconds: [])
        try Data([9, 9]).write(to: junk.appending(path: "chunk-0001.m4a"))
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: empty.path))
        #expect(!FileManager.default.fileExists(atPath: junk.path))
        #expect(rig.meetingFolders().isEmpty)
    }

    @Test func missingSessionJsonStillRescued() async throws {
        let rig = Rig()
        let id = UUID()
        try rig.makeFolder(id: id, chunkSeconds: [2], session: false)
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.count == 1)
        #expect(found.first?.id == id)
        let meta = try rig.meta(try #require(rig.meetingFolders().first))
        #expect(meta.recovered)
        #expect(meta.languageHint == .pl)
        #expect(meta.gaps.contains { $0.reason == .crash })
    }

    @Test func sessionJsonWithoutIdKeepsGaps() async throws {
        let rig = Rig()
        let id = UUID()
        let folder = try rig.makeFolder(id: id, chunkSeconds: [2], gaps: [MeetingGap(startS: 1, endS: 2, reason: .interruption)])
        let session = folder.appending(path: "session.json")
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: session)) as? [String: Any])
        json.removeValue(forKey: "id")
        try JSONSerialization.data(withJSONObject: json).write(to: session)
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.first?.id == id)
        let meta = try rig.meta(try #require(rig.meetingFolders().first))
        #expect(meta.languageHint == .en)
        #expect(abs(meta.startedAt.timeIntervalSince(rig.startedAt)) < 1)
        #expect(meta.gaps.count == 2)
        #expect(meta.gaps.first?.reason == .interruption)
    }

    @Test func leftoverStitchedFolderDoesNotStretchCrashGap() async throws {
        let rig = Rig()
        let folder = try rig.makeFolder(id: UUID(), chunkSeconds: [2])
        try rig.touch(folder.appending(path: "chunk-0001.m4a"), secondsAfterStart: 30)
        try rig.touch(folder.appending(path: "session.json"), secondsAfterStart: 40)
        let leftover = folder.appending(path: "stitched", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data([1]).write(to: leftover.appending(path: "audio.m4a"))
        try rig.touch(leftover.appending(path: "audio.m4a"), secondsAfterStart: 500)
        try rig.touch(leftover, secondsAfterStart: 500)
        _ = await rig.scanner().scan(excluding: [])
        let folderURL = try #require(rig.meetingFolders().first)
        let crash = try #require(try rig.meta(folderURL).gaps.last)
        #expect(abs(crash.startS - 30) < 1)
        #expect(abs(crash.endS - 40) < 1)
    }

    @Test func alreadyWrittenMeetingNotDuplicated() async throws {
        let rig = Rig()
        let id = UUID()
        try rig.makeFolder(id: id, chunkSeconds: [2])
        _ = await rig.scanner().scan(excluding: [])
        #expect(rig.meetingFolders().count == 1)
        // A crash after the meeting was written but before the leftovers were deleted.
        let again = try rig.makeFolder(id: id, chunkSeconds: [2])
        let found = await rig.scanner().scan(excluding: [])
        #expect(found.isEmpty)
        #expect(rig.meetingFolders().count == 1)
        #expect(!FileManager.default.fileExists(atPath: again.path))
    }

    @Test func excludedSessionUntouched() async throws {
        let rig = Rig()
        let live = UUID()
        let folder = try rig.makeFolder(id: live, chunkSeconds: [2])
        let found = await rig.scanner().scan(excluding: [live])
        #expect(found.isEmpty)
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "chunk-0001.m4a").path))
        #expect(rig.meetingFolders().isEmpty)
    }
}
