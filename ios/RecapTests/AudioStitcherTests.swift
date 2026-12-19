import AVFoundation
import Foundation
import Testing
@testable import Recap

@MainActor
struct AudioStitcherTests {
    private func makeChunks(seconds: Int) throws -> (urls: [URL], dir: URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "recap-stitch-\(UUID().uuidString)", directoryHint: .isDirectory)
        let writer = try ChunkWriter(
            directory: dir,
            session: SessionFile(id: "x", languageHint: .pl, startedAt: Date())
        )
        for _ in 0..<(seconds * 10) { try writer.append(FakeAudioCapture.makeBuffer(frames: 4_800)) }
        writer.closeChunk()
        return (writer.chunkURLs, dir)
    }

    @Test func joinsChunksIntoOneRecording() async throws {
        let (urls, dir) = try makeChunks(seconds: 65)
        defer { try? FileManager.default.removeItem(at: dir) }
        let output = dir.appending(path: "out/audio.m4a")
        let duration = try await AudioStitcher.stitch(chunks: urls, to: output)
        #expect(abs(duration - 65) < 1)
        let file = try AVAudioFile(forReading: output)
        #expect(abs(Float(file.length) / Float(file.fileFormat.sampleRate) - 65) < 1)
    }

    @Test func unreadableChunkIsDroppedNotFatal() async throws {
        var (urls, dir) = try makeChunks(seconds: 65)
        defer { try? FileManager.default.removeItem(at: dir) }
        let garbage = dir.appending(path: "chunk-0004.m4a")
        try Data([0x00, 0x01, 0x02, 0x03, 0x04]).write(to: garbage)
        urls.append(garbage)
        let duration = try await AudioStitcher.stitch(chunks: urls, to: dir.appending(path: "out/audio.m4a"))
        #expect(abs(duration - 65) < 1)
    }
}
