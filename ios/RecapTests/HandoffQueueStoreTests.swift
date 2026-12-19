import Foundation
import Testing
@testable import Recap

struct HandoffQueueStoreTests {
    private let stamp = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry() -> QueueEntry {
        QueueEntry(folder: "2026-12-19T09-05-03Z_abcdef12", revision: 1,
                   files: [QueueFile(name: "audio.m4a", size: 5, sha256: "aa", state: .copied), QueueFile(name: "DONE.json", size: 2, sha256: "dd")],
                   attempts: 2, nextAttemptAt: stamp, lastError: .quota, enqueuedAt: stamp, handedOffAt: stamp, uploadedAt: stamp)
    }

    private func write(_ json: String, in dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: dir.appending(path: HandoffQueueStore.fileName))
    }

    @Test func roundTrips() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HandoffQueueStore(directory: dir)
        try store.save(QueueSnapshot(entries: [entry()]))
        #expect(store.load().entries == [entry()])
    }

    @Test func missingFileIsEmpty() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(HandoffQueueStore(directory: dir).load() == QueueSnapshot())
    }

    @Test func eachOptionalKeyMissingFallsBackToItsDefault() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HandoffQueueStore(directory: dir)
        try write(#"{"entries":[{"folder":"f","revision":3,"files":[{"name":"audio.m4a","size":5}]}]}"#, in: dir)
        let loaded = try #require(store.load().entries.first)
        #expect(loaded.attempts == 0)
        #expect(loaded.lastError == nil && loaded.enqueuedAt == nil && loaded.handedOffAt == nil && loaded.uploadedAt == nil)
        #expect(loaded.files.first?.state == .queued)
        #expect(loaded.revision == 3)
    }

    @Test func unknownKeysSurviveASave() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HandoffQueueStore(directory: dir)
        try write(#"{"future":{"a":[1,2]},"entries":[{"folder":"f","revision":1,"files":[{"name":"audio.m4a","size":5}],"newer":"x"}]}"#, in: dir)
        let snapshot = store.load()
        #expect(snapshot.entries.first?.extra["newer"] == .string("x"))
        try store.save(snapshot)
        let again = store.load()
        #expect(again.entries.first?.extra["newer"] == .string("x"))
        #expect(again.extra["future"] != nil)
    }

    @Test func aNewerSchemaNumberIsNotLoweredBySave() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HandoffQueueStore(directory: dir)
        try write(#"{"schema":2,"entries":[{"folder":"f","revision":1,"files":[{"name":"audio.m4a","size":5}]}]}"#, in: dir)
        try store.save(store.load())
        let saved = try JSONDecoder().decode([String: JSONValue].self, from: Data(contentsOf: dir.appending(path: HandoffQueueStore.fileName)))
        #expect(saved["schema"] == .number(2))
    }

    @Test func aFreshFileIsWrittenAsSchemaOne() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        try HandoffQueueStore(directory: dir).save(QueueSnapshot(entries: [entry()]))
        let saved = try JSONDecoder().decode([String: JSONValue].self, from: Data(contentsOf: dir.appending(path: HandoffQueueStore.fileName)))
        #expect(saved["schema"] == .number(1))
    }

    @Test func unknownStateAndErrorBecomeDefaults() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        try write(#"{"entries":[{"folder":"f","revision":1,"last_error":"weird","files":[{"name":"a","size":1,"state":"teleported"}]}]}"#, in: dir)
        let loaded = try #require(HandoffQueueStore(directory: dir).load().entries.first)
        #expect(loaded.lastError == nil)
        #expect(loaded.files.first?.state == .queued)
    }

    @Test func corruptFileIsSetAsideNotDeleted() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        try write("not json {{{", in: dir)
        #expect(HandoffQueueStore(directory: dir).load() == QueueSnapshot())
        let aside = dir.appending(path: HandoffQueueStore.corruptName)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not json {{{")
    }

    @Test func saveLeavesNoTemporaryFile() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        try HandoffQueueStore(directory: dir).save(QueueSnapshot(entries: [entry()]))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == [HandoffQueueStore.fileName])
    }

    @Test func anEntryWithAnUnusableFileEntryIsDroppedWhole() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        try write(#"""
        {"entries":[
          {"folder":"a","revision":1,"files":[{"name":"audio.m4a","size":5},{"name":"","size":1}]},
          {"folder":"b","revision":1,"files":[{"name":"audio.m4a","size":"big"}]},
          {"folder":"c","revision":1,"files":[{"size":3}]},
          {"folder":"d","revision":1,"files":[]},
          {"folder":"e","revision":1,"files":[{"name":"audio.m4a","size":5}]}
        ]}
        """#, in: dir)
        #expect(HandoffQueueStore(directory: dir).load().entries.map(\.folder) == ["e"])
    }

    @Test func anUnreadableExistingFileIsKeptAndNeverWrittenOver() throws {
        let dir = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: dir) }
        // A directory where the file should be: it exists, and reading it as data fails.
        let blocker = dir.appending(path: HandoffQueueStore.fileName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)
        let store = HandoffQueueStore(directory: dir)
        #expect(store.load() == QueueSnapshot())
        #expect(throws: HandoffQueueStore.StoreError.self) { try store.save(QueueSnapshot(entries: [entry()])) }
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: blocker.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }
}
