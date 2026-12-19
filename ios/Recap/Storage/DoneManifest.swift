import CryptoKit
import Foundation

/// `DONE.json`: written last, lists every file of the meeting with its size and SHA-256.
nonisolated struct DoneManifest: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var name: String
        var size: Int64
        var sha256: String

        init(name: String, size: Int64, sha256: String) {
            self.name = name
            self.size = size
            self.sha256 = sha256
        }

        private enum Keys: String, CodingKey { case name, size, sha256 }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
            size = try c.decodeIfPresent(Int64.self, forKey: .size) ?? -1
            sha256 = try c.decodeIfPresent(String.self, forKey: .sha256) ?? ""
        }
    }

    var schema: Int = 1
    var revision: Int = 1
    var writtenAt: Date = Date(timeIntervalSince1970: 0)
    var files: [Entry] = []

    init(schema: Int = 1, revision: Int = 1, writtenAt: Date, files: [Entry]) {
        self.schema = schema
        self.revision = revision
        self.writtenAt = writtenAt
        self.files = files
    }

    private enum Keys: String, CodingKey { case schema, revision, writtenAt = "written_at", files }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 1
        let written = try c.decodeIfPresent(String.self, forKey: .writtenAt)
        writtenAt = written.flatMap(MeetingTimestamp.parse)?.date ?? Date(timeIntervalSince1970: 0)
        files = try c.decodeIfPresent([Entry].self, forKey: .files) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(schema, forKey: .schema)
        try c.encode(revision, forKey: .revision)
        try c.encode(MeetingTimestamp.format(writtenAt, in: .gmt), forKey: .writtenAt)
        try c.encode(files, forKey: .files)
    }

    /// Size and lowercase-hex SHA-256 of a file, hashed in 1 MiB reads so a long recording never sits in memory.
    static func entry(for url: URL) throws -> Entry {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var size: Int64 = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            size += Int64(chunk.count)
        }
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return Entry(name: url.lastPathComponent, size: size, sha256: hex)
    }
}
