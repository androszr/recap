import Foundation
import Testing
@testable import Recap

/// Delegates to the real file system and records every write, optionally failing one.
final class RecordingFileSystem: MeetingFileSystem, @unchecked Sendable {
    struct Failure: Error {}
    private let live = LiveMeetingFileSystem()
    private(set) var writes: [String] = []
    var failOn: String?

    private func record(_ url: URL) throws {
        writes.append(url.lastPathComponent)
        if url.lastPathComponent == failOn { throw Failure() }
    }

    func createDirectory(at url: URL) throws { try live.createDirectory(at: url) }
    func writeAtomically(_ data: Data, to url: URL) throws { try record(url); try live.writeAtomically(data, to: url) }
    func copyAtomically(from source: URL, to url: URL) throws { try record(url); try live.copyAtomically(from: source, to: url) }
    func removeItem(at url: URL) throws { try live.removeItem(at: url) }
    func contentsOfDirectory(at url: URL) throws -> [URL] { try live.contentsOfDirectory(at: url) }
    func fileExists(at url: URL) -> Bool { live.fileExists(at: url) }
}

func makeTempRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appending(path: "recap-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

func sampleMeta(id: UUID = UUID(), startedAt: Date = MeetingFixture.utc("2026-12-19T09:05:03Z"), timeZone: TimeZone = .gmt) -> MeetingMeta {
    MeetingMeta(id: id, startedAt: startedAt, endedAt: startedAt.addingTimeInterval(2), durationS: 2, timeZone: timeZone)
}

struct DoneManifestTests {
    private let audio = MeetingFixture.folder.appending(path: "audio.m4a")

    @Test func fixtureManifestMatchesTheFilesOnDisk() throws {
        let manifest = try JSONDecoder().decode(DoneManifest.self, from: MeetingFixture.data("DONE.json"))
        #expect(manifest.revision == 1)
        #expect(manifest.files.map(\.name) == ["audio.m4a", "meta.json"])
        for entry in manifest.files {
            let real = try DoneManifest.entry(for: MeetingFixture.folder.appending(path: entry.name))
            #expect(real.size == entry.size)
            #expect(real.sha256 == entry.sha256)
        }
    }

    @Test func manifestMissingKeysDecodesWithDefaults() throws {
        let manifest = try JSONDecoder().decode(DoneManifest.self, from: Data(#"{"files":[{"name":"a"}]}"#.utf8))
        #expect(manifest.schema == 1)
        #expect(manifest.revision == 1)
        #expect(manifest.writtenAt == Date(timeIntervalSince1970: 0))
        #expect(manifest.files == [.init(name: "a", size: -1, sha256: "")])
        #expect(try JSONDecoder().decode(DoneManifest.self, from: Data("{}".utf8)).files.isEmpty)
    }

    @Test func doneIsWrittenLast() throws {
        let fake = RecordingFileSystem()
        let writer = MeetingFolderWriter(root: try makeTempRoot(), fileSystem: fake, notificationCenter: NotificationCenter())
        _ = try writer.write(audio: audio, meta: sampleMeta())
        #expect(fake.writes == ["audio.m4a", "meta.json", "DONE.json"])
    }

    @Test func aFailedWriteLeavesNoDoneAndNoNotification() throws {
        let fake = RecordingFileSystem()
        fake.failOn = "meta.json"
        let center = NotificationCenter()
        var posted = 0
        let token = center.addObserver(forName: .meetingRevisionWritten, object: nil, queue: nil) { _ in posted += 1 }
        defer { center.removeObserver(token) }
        let writer = MeetingFolderWriter(root: try makeTempRoot(), fileSystem: fake, notificationCenter: center)
        #expect(throws: (any Error).self) { try writer.write(audio: audio, meta: sampleMeta()) }
        #expect(!fake.writes.contains("DONE.json"))
        #expect(posted == 0)
    }

    @Test func aFailedRewriteLeavesNoStaleDone() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let meta = sampleMeta()
        let folder = try MeetingFolderWriter(root: root, notificationCenter: NotificationCenter()).write(audio: audio, meta: meta)
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "DONE.json").path()))

        let fake = RecordingFileSystem()
        fake.failOn = "meta.json"
        let rewriter = MeetingFolderWriter(root: root, fileSystem: fake, notificationCenter: NotificationCenter())
        var retitled = meta
        retitled.title = "Renamed"
        #expect(throws: (any Error).self) { try rewriter.write(audio: audio, meta: retitled, revision: 2) }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "DONE.json").path()))
    }

    @Test func oneWritePostsOneRevisionNotification() throws {
        let center = NotificationCenter()
        var received: [MeetingRevisionWritten] = []
        let token = center.addObserver(forName: .meetingRevisionWritten, object: nil, queue: nil) { note in
            if let value = MeetingRevisionWritten(note) { received.append(value) }
        }
        defer { center.removeObserver(token) }
        let writer = MeetingFolderWriter(root: try makeTempRoot(), notificationCenter: center)
        let folder = try writer.write(audio: audio, meta: sampleMeta())
        #expect(received == [MeetingRevisionWritten(folder: folder, revision: 1)])
    }

    @Test func aRealWriteProducesAVerifiableFolder() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let writer = MeetingFolderWriter(root: root, notificationCenter: NotificationCenter())
        let folder = try writer.write(audio: audio, meta: sampleMeta())
        let manifest = try JSONDecoder().decode(DoneManifest.self, from: Data(contentsOf: folder.appending(path: "DONE.json")))
        #expect(manifest.files.count == 2)
        for entry in manifest.files {
            #expect(try DoneManifest.entry(for: folder.appending(path: entry.name)) == entry)
        }
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: folder.path()).filter { $0.hasSuffix(".tmp") }
        #expect(leftovers.isEmpty)
    }

    @Test func aNewerSchemaFolderIsNotOverwritten() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let meta = sampleMeta()
        let folder = root.appending(path: MeetingFolder.name(startedAt: meta.startedAt, id: meta.id), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var object = try MeetingFixture.metaObject()
        object["schema"] = 2
        try JSONSerialization.data(withJSONObject: object).write(to: folder.appending(path: "meta.json"))
        let writer = MeetingFolderWriter(root: root, notificationCenter: NotificationCenter())
        #expect(throws: MeetingFolderWriter.Error.newerSchema) { try writer.write(audio: audio, meta: meta) }
    }

    @Test func anExistingSchema2MetaWithoutIDIsNotOverwritten() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let meta = sampleMeta()
        let folder = root.appending(path: MeetingFolder.name(startedAt: meta.startedAt, id: meta.id), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"schema": 2}"#.utf8).write(to: folder.appending(path: "meta.json"))
        let writer = MeetingFolderWriter(root: root, notificationCenter: NotificationCenter())
        #expect(throws: MeetingFolderWriter.Error.newerSchema) { try writer.write(audio: audio, meta: meta) }
    }
}
