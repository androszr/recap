import Foundation
import Testing
@testable import Recap

/// Real disk work, recorded; any call can be made to fail.
nonisolated final class RecordingFS: FileSystem, @unchecked Sendable {
    private let live = LocalFileSystem()
    private let lock = NSLock()
    private var log: [String] = []
    var failCopy: Error?
    var failSize: Int64?
    var upload = UploadValues()

    var ops: [String] { lock.lock(); defer { lock.unlock() }; return log }
    private func note(_ text: String) { lock.lock(); log.append(text); lock.unlock() }

    func createDirectory(at url: URL) throws { note("mkdir \(url.path)"); try live.createDirectory(at: url) }
    func copy(from source: URL, to destination: URL) throws {
        note("copy \(destination.path)")
        if let failCopy { throw failCopy }
        try live.copy(from: source, to: destination)
    }
    func move(from source: URL, to destination: URL) throws { note("move \(source.path) -> \(destination.path)"); try live.move(from: source, to: destination) }
    func replace(_ destination: URL, with source: URL) throws { note("replace \(destination.path)"); try live.replace(destination, with: source) }
    func exists(_ url: URL) -> Bool { live.exists(url) }
    func size(of url: URL) throws -> Int64 { if let failSize { return failSize }; return try live.size(of: url) }
    func uploadValues(of url: URL) -> UploadValues { upload }
}

struct FolderTargetTests {
    private let folder = "2026-12-19T09-05-03Z_abcdef12"

    private struct Rig {
        let root: URL
        let source: URL
        let store: FakeBookmarkStore
        let fs: RecordingFS
        let target: FolderTarget
    }

    private func rig(chosen: Bool = true, resolves: Bool = true, accessible: Bool = true, reports: Bool = false) throws -> Rig {
        let base = try makeTempRoot()
        let root = base.appending(path: "bob-meetings", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = base.appending(path: "source.bin")
        try Data("hello".utf8).write(to: source)
        let store = FakeBookmarkStore()
        store.directories = [root]
        store.resolution = resolves ? (root, false) : nil
        let bookmark = FolderBookmark(store: store, notificationCenter: NotificationCenter())
        if chosen { try bookmark.choose(root) }
        let fs = RecordingFS()
        let target = FolderTarget(bookmark: bookmark, fileSystem: fs, reportsUploadStatus: reports, startAccessing: { _ in accessible }, stopAccessing: { _ in })
        return Rig(root: root, source: source, store: store, fs: fs, target: target)
    }

    private func clean(_ rig: Rig) { try? FileManager.default.removeItem(at: rig.root.deletingLastPathComponent()) }

    private func destination(_ rig: Rig, _ file: String) -> URL {
        rig.root.resolvingSymlinksInPath().appending(path: folder).appending(path: file)
    }

    @Test func writesEachFileThroughAPartialThenRenames() throws {
        let rig = try rig()
        defer { clean(rig) }
        try rig.target.prepare()
        for name in ["audio.m4a", "meta.json", "DONE.json"] {
            try rig.target.write(file: name, from: rig.source, folder: folder, expectedSize: 5)
        }
        for name in ["audio.m4a", "meta.json", "DONE.json"] {
            #expect(try Data(contentsOf: destination(rig, name)) == Data("hello".utf8))
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: destination(rig, "x").deletingLastPathComponent().path).sorted()
        #expect(names == ["DONE.json", "audio.m4a", "meta.json"])
        let ops = rig.fs.ops
        let copy = try #require(ops.firstIndex { $0.hasPrefix("copy") && $0.hasSuffix(".audio.m4a.partial") })
        let move = try #require(ops.firstIndex { $0.hasPrefix("move") && $0.hasSuffix("audio.m4a") })
        #expect(copy < move)
    }

    @Test func aLeftoverPartialIsReplacedAndAnExistingFileSwapped() throws {
        let rig = try rig()
        defer { clean(rig) }
        try rig.target.prepare()
        let dir = destination(rig, "x").deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: dir.appending(path: ".meta.json.partial"))
        try Data("old!".utf8).write(to: dir.appending(path: "meta.json"))
        try rig.target.write(file: "meta.json", from: rig.source, folder: folder, expectedSize: 5)
        #expect(try Data(contentsOf: dir.appending(path: "meta.json")) == Data("hello".utf8))
        #expect(rig.fs.ops.contains { $0.hasPrefix("replace") })
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: ".meta.json.partial").path))
    }

    @Test func aSizeMismatchIsTransient() throws {
        let rig = try rig()
        defer { clean(rig) }
        try rig.target.prepare()
        rig.fs.failSize = 4
        #expect(throws: HandoffError.transient) {
            try rig.target.write(file: "audio.m4a", from: rig.source, folder: folder, expectedSize: 5)
        }
    }

    @Test func prepareReportsTheStateOfTheFolder() throws {
        let none = try rig(chosen: false)
        defer { clean(none) }
        #expect(throws: HandoffError.noFolder) { try none.target.prepare() }

        let lost = try rig(resolves: false)
        defer { clean(lost) }
        #expect(throws: HandoffError.folderLost) { try lost.target.prepare() }

        let refused = try rig(accessible: false)
        defer { clean(refused) }
        #expect(throws: HandoffError.unavailable) { try refused.target.prepare() }
    }

    @Test func errorsMapToTheirKind() throws {
        let rig = try rig()
        defer { clean(rig) }
        try rig.target.prepare()
        let cases: [(Error, HandoffError)] = [
            (CocoaError(.fileWriteNoPermission), .blockedByPolicy),
            (CocoaError(.fileReadNoPermission), .blockedByPolicy),
            (POSIXError(.EACCES), .blockedByPolicy),
            (POSIXError(.EPERM), .blockedByPolicy),
            (CocoaError(.fileWriteOutOfSpace), .quota),
            (POSIXError(.ENOSPC), .quota),
            (POSIXError(.EDQUOT), .quota),
            (POSIXError(.EIO), .transient),
            (CocoaError(.fileNoSuchFile), .transient),
        ]
        for (error, expected) in cases {
            rig.fs.failCopy = error
            #expect(throws: expected) {
                try rig.target.write(file: "audio.m4a", from: rig.source, folder: folder, expectedSize: 5)
            }
        }
    }

    @Test func touchesNothingOutsideTheRoot() throws {
        let rig = try rig()
        defer { clean(rig) }
        let bystander = rig.root.appending(path: "keep.txt")
        try Data("mine".utf8).write(to: bystander)
        try rig.target.prepare()
        try rig.target.write(file: "audio.m4a", from: rig.source, folder: folder, expectedSize: 5)
        #expect(throws: HandoffError.transient) {
            try rig.target.write(file: "audio.m4a", from: rig.source, folder: "../escape", expectedSize: 5)
        }
        #expect(try Data(contentsOf: bystander) == Data("mine".utf8))
        let rootPath = rig.root.resolvingSymlinksInPath().path
        for op in rig.fs.ops {
            for path in op.split(separator: " ").filter({ $0.hasPrefix("/") }) {
                #expect(path.hasPrefix(rootPath), "\(op)")
            }
        }
    }

    @Test func statusFollowsTheReportingSwitch() throws {
        let off = try rig(reports: false)
        defer { clean(off) }
        try off.target.prepare()
        off.fs.upload = UploadValues(isUploading: false, isUploaded: true)
        #expect(off.target.status(folder: folder) == .handedOver)

        let on = try rig(reports: true)
        defer { clean(on) }
        try on.target.prepare()
        #expect(on.target.status(folder: folder) == .handedOver)
        on.fs.upload = UploadValues(isUploading: true, isUploaded: false)
        #expect(on.target.status(folder: folder) == .uploading)
        on.fs.upload = UploadValues(isUploading: false, isUploaded: true)
        #expect(on.target.status(folder: folder) == .uploaded)
    }
}
