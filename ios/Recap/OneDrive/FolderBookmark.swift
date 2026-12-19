import Foundation

/// The test seam under `FolderBookmark`: where the bookmark bytes live and how a URL becomes and leaves one.
protocol BookmarkStore {
    func loadBookmark() -> Data?
    func saveBookmark(_ data: Data) throws
    func loadMeta() -> Data?
    func saveMeta(_ data: Data) throws
    func makeBookmark(for url: URL) throws -> Data
    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool)
    func isDirectory(_ url: URL) -> Bool
    func startAccessing(_ url: URL) -> Bool
    func stopAccessing(_ url: URL)
}

/// The real store: two files in a directory (Application Support), written atomically. Never UserDefaults.
struct FileBookmarkStore: BookmarkStore {
    let directory: URL

    private var bookmarkURL: URL { directory.appending(path: "onedrive-folder.bookmark") }
    private var metaURL: URL { directory.appending(path: "onedrive-folder.json") }

    func loadBookmark() -> Data? { try? Data(contentsOf: bookmarkURL) }
    func loadMeta() -> Data? { try? Data(contentsOf: metaURL) }

    func saveBookmark(_ data: Data) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: bookmarkURL, options: .atomic)
    }

    func saveMeta(_ data: Data) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: metaURL, options: .atomic)
    }

    func makeBookmark(for url: URL) throws -> Data {
        // On iOS the picker's URL carries its security scope implicitly; `.withSecurityScope` is macOS-only.
        try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        return (url, stale)
    }

    func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    func startAccessing(_ url: URL) -> Bool { url.startAccessingSecurityScopedResource() }
    func stopAccessing(_ url: URL) { url.stopAccessingSecurityScopedResource() }
}

/// What is remembered beside the bookmark. Decodes tolerantly: a missing key, a bad file or no file means defaults.
struct FolderMeta: Codable, Equatable {
    static let defaultName = "OneDrive folder"

    var displayName: String
    var savedAt: Date?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case savedAt = "saved_at"
    }

    init(displayName: String = FolderMeta.defaultName, savedAt: Date? = nil) {
        self.displayName = displayName
        self.savedAt = savedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try? c.decodeIfPresent(String.self, forKey: .displayName)
        displayName = (name?.isEmpty == false ? name : nil) ?? Self.defaultName
        let stamp = try? c.decodeIfPresent(String.self, forKey: .savedAt)
        savedAt = stamp.flatMap { ISO8601DateFormatter().date(from: $0) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(displayName, forKey: .displayName)
        if let savedAt { try c.encode(ISO8601DateFormatter().string(from: savedAt), forKey: .savedAt) }
    }

    static func decode(_ data: Data?) -> FolderMeta {
        guard let data, let meta = try? JSONDecoder().decode(FolderMeta.self, from: data) else { return FolderMeta() }
        return meta
    }
}

/// The remembered OneDrive folder: choose it once, resolve it on every launch and foreground.
final class FolderBookmark {
    enum LostReason: String { case unresolvable, notDirectory = "not_directory" }

    enum State: Equatable {
        case notChosen
        case ready(url: URL, name: String)
        case lost(LostReason)
    }

    private let store: BookmarkStore
    private let now: () -> Date
    private let notificationCenter: NotificationCenter

    init(store: BookmarkStore, now: @escaping () -> Date = Date.init, notificationCenter: NotificationCenter = .default) {
        self.store = store
        self.now = now
        self.notificationCenter = notificationCenter
    }

    /// Saves the bookmark, then its meta. The security scope is open for exactly the duration of the call.
    func choose(_ url: URL) throws {
        let started = store.startAccessing(url)
        defer { if started { store.stopAccessing(url) } }
        try save(url)
        // The hand-off retries what was waiting for a folder.
        notificationCenter.post(name: .oneDriveFolderChosen, object: nil)
    }

    /// A lost folder keeps its bookmark (the OneDrive app may come back); only a new choice overwrites it.
    func resolve() -> (state: State, refreshed: Bool) {
        guard let data = store.loadBookmark() else { return (.notChosen, false) }
        let resolved: (url: URL, isStale: Bool)
        do { resolved = try store.resolve(data) } catch { return (.lost(.unresolvable), false) }
        let url = resolved.url
        let started = store.startAccessing(url)
        defer { if started { store.stopAccessing(url) } }
        guard store.isDirectory(url) else { return (.lost(.notDirectory), false) }
        var refreshed = false
        if resolved.isStale {
            // Re-saved once from the resolved URL; a failure leaves the old bytes and tries again next time.
            refreshed = (try? save(url)) != nil
        }
        let name = url.lastPathComponent.isEmpty ? FolderMeta.decode(store.loadMeta()).displayName : url.lastPathComponent
        return (.ready(url: url, name: name), refreshed)
    }

    private func save(_ url: URL) throws {
        let bytes = try store.makeBookmark(for: url)
        try store.saveBookmark(bytes)
        let meta = FolderMeta(displayName: url.lastPathComponent, savedAt: now())
        try store.saveMeta(JSONEncoder().encode(meta))
    }

    /// Last path component against the expected name, ignoring capitals. `bob-meetings2` is not expected.
    static func isNamedAsExpected(_ name: String, expected: String) -> Bool {
        let last = (name as NSString).lastPathComponent
        return last.compare(expected, options: .caseInsensitive) == .orderedSame
    }

    func isNamedAsExpected(_ name: String, expected: String) -> Bool {
        Self.isNamedAsExpected(name, expected: expected)
    }
}
