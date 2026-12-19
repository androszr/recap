import AVFoundation
import Foundation
import Testing
@testable import Recap

@MainActor
struct ChunkWriterTests {
    private func makeWriter() throws -> (ChunkWriter, URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "recap-chunks-\(UUID().uuidString)", directoryHint: .isDirectory)
        let session = SessionFile(id: "abc", languageHint: .en, startedAt: Date(timeIntervalSince1970: 1_800_000_000))
        return (try ChunkWriter(directory: dir, session: session), dir)
    }

    private func append(_ seconds: Int, to writer: ChunkWriter) throws {
        for _ in 0..<(seconds * 10) { try writer.append(FakeAudioCapture.makeBuffer(frames: 4_800)) }
    }

    private func names(in dir: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix("chunk-") }.sorted()
    }

    @Test func rollsOverEvery30Seconds() throws {
        let (writer, dir) = try makeWriter()
        defer { try? FileManager.default.removeItem(at: dir) }
        try append(65, to: writer)
        writer.closeChunk()
        #expect(names(in: dir) == ["chunk-0001.m4a", "chunk-0002.m4a", "chunk-0003.m4a"])
    }

    @Test func closedChunkOpensAt48kHzMono() throws {
        let (writer, dir) = try makeWriter()
        defer { try? FileManager.default.removeItem(at: dir) }
        try append(65, to: writer)
        writer.closeChunk()
        let expected = [1_440_000, 1_440_000, 240_000]
        for (url, frames) in zip(writer.chunkURLs, expected) {
            let file = try AVAudioFile(forReading: url)
            #expect(file.fileFormat.sampleRate == 48_000)
            #expect(file.fileFormat.channelCount == 1)
            #expect(abs(Int(file.length) - frames) < 4_800)
        }
    }

    @Test func closeChunkOnPauseStartsNextNumber() throws {
        let (writer, dir) = try makeWriter()
        defer { try? FileManager.default.removeItem(at: dir) }
        try append(1, to: writer)
        writer.closeChunk()
        try append(1, to: writer)
        writer.closeChunk()
        #expect(names(in: dir) == ["chunk-0001.m4a", "chunk-0002.m4a"])
    }

    @Test func sessionJsonWrittenAtBoundaries() throws {
        let (writer, dir) = try makeWriter()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "session.json")
        var session = try JSONDecoder().decode(SessionFile.self, from: Data(contentsOf: url))
        #expect(session.id == "abc")
        #expect(session.languageHint == .en)
        #expect(abs(session.startedAt.timeIntervalSince1970 - 1_800_000_000) < 1)
        #expect(session.gaps.isEmpty)
        try writer.setLanguageHint(.mixed)
        session = try JSONDecoder().decode(SessionFile.self, from: Data(contentsOf: url))
        #expect(session.languageHint == .mixed)
    }
}
