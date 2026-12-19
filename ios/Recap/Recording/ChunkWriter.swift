import AVFoundation

/// `InProgress/<id>/session.json`: what step 04's recovery needs to find a meeting again.
/// Every key has a default on read.
nonisolated struct SessionFile: Codable, Equatable, Sendable {
    /// Pass the folder's creation date in `JSONDecoder.userInfo` to stand in for a missing `started_at`.
    static let folderDateKey = CodingUserInfoKey(rawValue: "recap.session.folderDate")!

    var schema: Int = 1
    var id: String
    var languageHint: LanguageHint
    var startedAt: Date
    var gaps: [MeetingGap]

    init(id: String, languageHint: LanguageHint, startedAt: Date, gaps: [MeetingGap] = []) {
        self.id = id
        self.languageHint = languageHint
        self.startedAt = startedAt
        self.gaps = gaps
    }

    private enum Keys: String, CodingKey {
        case schema, id, languageHint = "language_hint", startedAt = "started_at", gaps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        // A missing id is filled in by recovery (the folder name, else a new one).
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        languageHint = try c.decodeIfPresent(LanguageHint.self, forKey: .languageHint) ?? .pl
        let text = try c.decodeIfPresent(String.self, forKey: .startedAt)
        startedAt = text.flatMap(MeetingTimestamp.parse)?.date
            ?? (decoder.userInfo[Self.folderDateKey] as? Date)
            ?? Date()
        gaps = try c.decodeIfPresent([MeetingGap].self, forKey: .gaps) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(schema, forKey: .schema)
        try c.encode(id, forKey: .id)
        try c.encode(languageHint, forKey: .languageHint)
        try c.encode(MeetingTimestamp.format(startedAt, in: .current), forKey: .startedAt)
        try c.encode(gaps, forKey: .gaps)
    }
}

/// Records into `chunk-0001.m4a`, `chunk-0002.m4a` … of 30 seconds each, so a long meeting is never one fragile file.
final class ChunkWriter {
    /// 30 seconds at 48 kHz.
    static let framesPerChunk = 1_440_000
    static let sessionFileName = "session.json"

    let directory: URL
    private(set) var session: SessionFile
    private(set) var chunkURLs: [URL] = []
    private var file: AVAudioFile?
    private var framesInChunk = 0

    init(directory: URL, session: SessionFile) throws {
        self.directory = directory
        self.session = session
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try writeSession()
    }

    /// Writes the buffer, rolling to the next chunk when one fills. Returns how many chunks that call completed.
    @discardableResult
    func append(_ buffer: AVAudioPCMBuffer) throws -> Int {
        let total = Int(buffer.frameLength)
        var offset = 0
        var completed = 0
        while offset < total {
            if file == nil { try openNext() }
            let count = min(Self.framesPerChunk - framesInChunk, total - offset)
            let segment = (offset == 0 && count == total) ? buffer : try slice(buffer, from: offset, count: count)
            try file?.write(from: segment)
            framesInChunk += count
            offset += count
            if framesInChunk >= Self.framesPerChunk {
                closeChunk()
                completed += 1
            }
        }
        return completed
    }

    /// Finishes the current chunk; the next `append` opens the next number.
    func closeChunk() {
        file = nil
        framesInChunk = 0
    }

    func setLanguageHint(_ hint: LanguageHint) throws {
        session.languageHint = hint
        try writeSession()
    }

    /// Keeps the gaps found so far in `session.json`, so a crash after a call still knows about them.
    func setGaps(_ gaps: [MeetingGap]) throws {
        session.gaps = gaps
        try writeSession()
    }

    private func openNext() throws {
        let url = directory.appending(path: String(format: "chunk-%04d.m4a", chunkURLs.count + 1))
        file = try AVAudioFile(
            forWriting: url,
            settings: AudioFormat.current.fileSettings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        chunkURLs.append(url)
        framesInChunk = 0
        try writeSession()
    }

    private func writeSession() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // Temp file, then an atomic replace, so a crash never leaves half a file.
        try encoder.encode(session).write(to: directory.appending(path: Self.sessionFileName), options: .atomic)
    }

    private func slice(_ buffer: AVAudioPCMBuffer, from offset: Int, count: Int) throws -> AVAudioPCMBuffer {
        guard let out = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(count)),
              let source = buffer.floatChannelData, let target = out.floatChannelData else {
            throw CocoaError(.fileWriteUnknown)
        }
        for channel in 0..<Int(buffer.format.channelCount) {
            target[channel].update(from: source[channel] + offset, count: count)
        }
        out.frameLength = AVAudioFrameCount(count)
        return out
    }
}
