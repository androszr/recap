import Foundation
import OSLog

private nonisolated struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ string: String) { stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

nonisolated enum QueueFileState: String, Sendable { case queued, copied }

nonisolated struct QueueFile: Codable, Equatable, Sendable {
    var name: String
    var size: Int64
    var sha256: String
    var state: QueueFileState

    init(name: String, size: Int64, sha256: String, state: QueueFileState = .queued) {
        self.name = name
        self.size = size
        self.sha256 = sha256
        self.state = state
    }

    private enum Keys: String, CodingKey { case name, size, sha256, state }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        // A file with no usable name or size cannot be copied or checked; the whole entry is dropped.
        name = try c.decode(String.self, forKey: .name)
        size = try c.decode(Int64.self, forKey: .size)
        guard !name.isEmpty, size >= 0 else {
            throw DecodingError.dataCorruptedError(forKey: .name, in: c, debugDescription: "unusable file entry")
        }
        sha256 = try c.decodeIfPresent(String.self, forKey: .sha256) ?? ""
        let raw = (try? c.decodeIfPresent(String.self, forKey: .state)) ?? nil
        state = raw.flatMap(QueueFileState.init(rawValue:)) ?? .queued
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(name, forKey: .name)
        try c.encode(size, forKey: .size)
        try c.encode(sha256, forKey: .sha256)
        try c.encode(state.rawValue, forKey: .state)
    }
}

/// One revision of one meeting folder waiting to be copied. Stays in the queue, complete, until the meeting is deleted.
nonisolated struct QueueEntry: Codable, Equatable, Sendable {
    var folder: String
    var revision: Int
    var files: [QueueFile]
    var attempts: Int
    var nextAttemptAt: Date
    var lastError: HandoffError?
    var enqueuedAt: Date?
    var handedOffAt: Date?
    var uploadedAt: Date?
    /// Keys a newer build wrote that this one does not know; written back untouched.
    var extra: [String: JSONValue] = [:]

    init(folder: String, revision: Int, files: [QueueFile], attempts: Int = 0, nextAttemptAt: Date,
         lastError: HandoffError? = nil, enqueuedAt: Date? = nil, handedOffAt: Date? = nil, uploadedAt: Date? = nil) {
        self.folder = folder
        self.revision = revision
        self.files = files
        self.attempts = attempts
        self.nextAttemptAt = nextAttemptAt
        self.lastError = lastError
        self.enqueuedAt = enqueuedAt
        self.handedOffAt = handedOffAt
        self.uploadedAt = uploadedAt
    }

    var id: String { "\(folder)#\(revision)" }
    var isComplete: Bool { !files.isEmpty && files.allSatisfy { $0.state == .copied } }

    private static let known: Set<String> = [
        "folder", "revision", "files", "attempts", "next_attempt_at", "last_error", "enqueued_at", "handed_off_at", "uploaded_at",
    ]
    private enum Keys: String, CodingKey {
        case folder, revision, files, attempts
        case nextAttemptAt = "next_attempt_at", lastError = "last_error"
        case enqueuedAt = "enqueued_at", handedOffAt = "handed_off_at", uploadedAt = "uploaded_at"
    }

    private static func date(_ c: KeyedDecodingContainer<Keys>, _ key: Keys) -> Date? {
        guard let text = (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
        return ISO8601DateFormatter().date(from: text)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        // An entry with no folder or revision names nothing to copy; the store drops it.
        folder = try c.decode(String.self, forKey: .folder)
        revision = try c.decode(Int.self, forKey: .revision)
        files = try c.decode([QueueFile].self, forKey: .files)
        guard !files.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .files, in: c, debugDescription: "no files")
        }
        attempts = (try? c.decodeIfPresent(Int.self, forKey: .attempts)) ?? 0
        nextAttemptAt = Self.date(c, .nextAttemptAt) ?? Date()
        let raw = (try? c.decodeIfPresent(String.self, forKey: .lastError)) ?? nil
        lastError = raw.flatMap(HandoffError.init(rawValue:))
        enqueuedAt = Self.date(c, .enqueuedAt)
        handedOffAt = Self.date(c, .handedOffAt)
        uploadedAt = Self.date(c, .uploadedAt)
        let all = try decoder.container(keyedBy: AnyKey.self)
        for key in all.allKeys where !Self.known.contains(key.stringValue) {
            extra[key.stringValue] = try? all.decode(JSONValue.self, forKey: key)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        let stamp = ISO8601DateFormatter()
        try c.encode(folder, forKey: .folder)
        try c.encode(revision, forKey: .revision)
        try c.encode(files, forKey: .files)
        try c.encode(attempts, forKey: .attempts)
        try c.encode(stamp.string(from: nextAttemptAt), forKey: .nextAttemptAt)
        try c.encodeIfPresent(lastError?.rawValue, forKey: .lastError)
        try c.encodeIfPresent(enqueuedAt.map(stamp.string(from:)), forKey: .enqueuedAt)
        try c.encodeIfPresent(handedOffAt.map(stamp.string(from:)), forKey: .handedOffAt)
        try c.encodeIfPresent(uploadedAt.map(stamp.string(from:)), forKey: .uploadedAt)
        var rest = encoder.container(keyedBy: AnyKey.self)
        for (key, value) in extra { try rest.encode(value, forKey: AnyKey(key)) }
    }
}

/// What the file holds: the entries, and any top-level key this build does not know.
nonisolated struct QueueSnapshot: Equatable, Sendable {
    var entries: [QueueEntry] = []
    var extra: [String: JSONValue] = [:]
}

/// `Application Support/handoff-queue.json`. Tolerant on read, atomic on write, a corrupt file set aside and never deleted.
nonisolated final class HandoffQueueStore: @unchecked Sendable {
    enum StoreError: Error { case unreadableFileKept }

    static let fileName = "handoff-queue.json"
    static let corruptName = "handoff-queue.corrupt.json"
    private static let log = Logger(subsystem: "recap", category: "handoff-queue")

    let directory: URL
    private let lock = NSLock()
    private var keepsUnreadableFile = false

    init(directory: URL) { self.directory = directory }

    private func setKeeping(_ value: Bool) { lock.lock(); keepsUnreadableFile = value; lock.unlock() }
    private var isKeeping: Bool { lock.lock(); defer { lock.unlock() }; return keepsUnreadableFile }

    private var fileURL: URL { directory.appending(path: Self.fileName) }
    private var corruptURL: URL { directory.appending(path: Self.corruptName) }

    private struct Lossy: Decodable {
        let entry: QueueEntry?
        init(from decoder: Decoder) throws { entry = try? QueueEntry(from: decoder) }
    }

    private struct Document: Decodable {
        var entries: [QueueEntry] = []
        var extra: [String: JSONValue] = [:]
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: AnyKey.self)
            for key in c.allKeys {
                if key.stringValue == "entries" {
                    entries = ((try? c.decode([Lossy].self, forKey: key)) ?? []).compactMap(\.entry)
                } else {
                    // `schema` rides along too, so a file a newer build wrote keeps its newer number.
                    extra[key.stringValue] = try? c.decode(JSONValue.self, forKey: key)
                }
            }
        }
    }

    func load() -> QueueSnapshot {
        setKeeping(false)
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return QueueSnapshot() }
        guard let data = try? Data(contentsOf: fileURL) else {
            // It is there but cannot be read (locked, permissions): never write over it this session.
            Self.log.error("handoff queue exists but cannot be read; kept as it is")
            setKeeping(true)
            return QueueSnapshot()
        }
        let decoder = JSONDecoder()
        if let document = try? decoder.decode(Document.self, from: data) {
            return QueueSnapshot(entries: document.entries, extra: document.extra)
        }
        if let lossy = try? decoder.decode([Lossy].self, from: data) {
            return QueueSnapshot(entries: lossy.compactMap(\.entry))
        }
        Self.log.error("handoff queue unreadable; set aside as \(Self.corruptName, privacy: .public)")
        setAside()
        return QueueSnapshot()
    }

    func save(_ snapshot: QueueSnapshot) throws {
        if isKeeping { throw StoreError.unreadableFileKept }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var root = snapshot.extra
        // Never lower the number a newer build wrote; this build's own shape is schema 1.
        if case .number(let written)? = root["schema"], written >= 1 {} else { root["schema"] = .number(1) }
        let entries = try JSONEncoder().encode(snapshot.entries)
        root["entries"] = try JSONDecoder().decode(JSONValue.self, from: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(JSONValue.object(root)).write(to: fileURL, options: .atomic)
    }

    private func setAside() {
        let manager = FileManager.default
        do {
            if manager.fileExists(atPath: corruptURL.path(percentEncoded: false)) {
                _ = try manager.replaceItemAt(corruptURL, withItemAt: fileURL)
            } else {
                try manager.moveItem(at: fileURL, to: corruptURL)
            }
        } catch {
            Self.log.error("could not set the corrupt queue aside: \(error.localizedDescription, privacy: .public)")
        }
    }
}
