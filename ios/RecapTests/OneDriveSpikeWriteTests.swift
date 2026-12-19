#if DEBUG
import Foundation
import Testing
@testable import Recap

@MainActor
struct OneDriveSpikeWriteTests {
    private func makeChosen() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "spike-chosen-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func writesTheBigFileThenDoneManifestInsideSpikeOnly() throws {
        let chosen = try makeChosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        let spike = OneDriveSpike()
        let run = try spike.write(into: chosen, byteCount: 1_048_576, now: Date(), id: UUID())

        let bin = run.appending(path: "spike-50mb.bin")
        let done = run.appending(path: "DONE.json")
        let binSize = try bin.resourceValues(forKeys: [.fileSizeKey]).fileSize
        #expect(binSize == 1_048_576)

        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: done)) as? [String: Any]
        let files = manifest?["files"] as? [[String: Any]]
        #expect(files?.first?["name"] as? String == "spike-50mb.bin")
        #expect(files?.first?["size"] as? Int == 1_048_576)

        let binDate = try bin.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate!
        let doneDate = try done.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate!
        #expect(doneDate >= binDate)

        let top = try FileManager.default.contentsOfDirectory(atPath: chosen.path)
        #expect(top == ["_spike"])
    }

    @Test func cleanUpRemovesSpikeAndLeavesSiblings() throws {
        let chosen = try makeChosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        let keep = chosen.appending(path: "keep.txt")
        try Data("keep".utf8).write(to: keep)
        let spike = OneDriveSpike()
        _ = try spike.write(into: chosen, byteCount: 1024, now: Date(), id: UUID())
        try spike.cleanUp(in: chosen)
        #expect(!FileManager.default.fileExists(atPath: SpikePaths.spikeRoot(in: chosen).path))
        #expect(FileManager.default.fileExists(atPath: keep.path))
    }

    @Test func cleanUpWithNoSpikeDoesNotThrow() throws {
        let chosen = try makeChosen()
        defer { try? FileManager.default.removeItem(at: chosen) }
        try OneDriveSpike().cleanUp(in: chosen)
    }
}
#endif
