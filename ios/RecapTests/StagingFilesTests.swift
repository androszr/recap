import Foundation
import Testing
@testable import Recap

struct StagingFilesTests {
    private func file(_ url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: url)
        return url
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    @Test func removesOnlyOurFilesDirectlyInsideTheTemporaryDirectory() throws {
        let base = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: base) }
        let tmp = base.appending(path: "tmp", directoryHint: .isDirectory)

        let ours = try file(tmp.appending(path: "handoff-1.partial"))
        StagingFiles.discard(ours, temporaryDirectory: tmp)
        #expect(!exists(ours))

        let otherName = try file(tmp.appending(path: "notes.bin"))
        let sibling = try file(base.appending(path: "tmp2/handoff-2.partial"))
        let outside = try file(base.appending(path: "handoff-3.partial"))
        let nested = try file(tmp.appending(path: "sub/handoff-4.partial"))
        let escape = try file(base.appending(path: "handoff-5.partial"))
        let escapePath = tmp.appending(path: "sub/../../handoff-5.partial")
        for url in [otherName, sibling, outside, nested, escapePath] {
            StagingFiles.discard(url, temporaryDirectory: tmp)
        }
        for url in [otherName, sibling, outside, nested, escape] { #expect(exists(url), "\(url.path)") }
    }

    @Test func aSymlinkInTheTemporaryDirectoryNeverReachesItsTarget() throws {
        let base = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: base) }
        let tmp = base.appending(path: "tmp", directoryHint: .isDirectory)
        let target = try file(base.appending(path: "keep/handoff-6.partial"))
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let link = tmp.appending(path: "handoff-6.partial")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        StagingFiles.discard(link, temporaryDirectory: tmp)
        #expect(exists(target))
    }
}
