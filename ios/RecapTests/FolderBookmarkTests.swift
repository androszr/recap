import Foundation
import Testing
@testable import Recap

struct BookmarkFailure: Error {}

final class FakeBookmarkStore: BookmarkStore {
    var bookmark: Data?
    var meta: Data?
    /// What `resolve` returns next; `nil` throws.
    var resolution: (url: URL, isStale: Bool)?
    var directories: Set<URL> = []
    var bookmarkSaves = 0
    var starts = 0
    var stops = 0
    var staleOnce = false
    var failMake = false

    func loadBookmark() -> Data? { bookmark }
    func saveBookmark(_ data: Data) throws { bookmark = data; bookmarkSaves += 1; if staleOnce { staleOnce = false; resolution?.isStale = false } }
    func loadMeta() -> Data? { meta }
    func saveMeta(_ data: Data) throws { meta = data }
    func makeBookmark(for url: URL) throws -> Data { if failMake { throw BookmarkFailure() }; return Data(url.path.utf8) }
    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        guard let resolution else { throw BookmarkFailure() }
        return resolution
    }
    func isDirectory(_ url: URL) -> Bool { directories.contains(url) }
    func startAccessing(_ url: URL) -> Bool { starts += 1; return true }
    func stopAccessing(_ url: URL) { stops += 1 }
}

struct FolderBookmarkTests {
    private let folder = URL(fileURLWithPath: "/OneDrive/bob-meetings", isDirectory: true)

    private func ready() -> (FolderBookmark, FakeBookmarkStore) {
        let store = FakeBookmarkStore()
        store.directories = [folder]
        store.resolution = (folder, false)
        return (FolderBookmark(store: store), store)
    }

    @Test func noBookmarkIsNotChosen() {
        let (bookmark, _) = ready()
        #expect(bookmark.resolve().state == .notChosen)
    }

    @Test func chooseThenResolveIsReadyWithName() throws {
        let (bookmark, store) = ready()
        try bookmark.choose(folder)
        let result = bookmark.resolve()
        #expect(result.state == .ready(url: folder, name: "bob-meetings"))
        #expect(!result.refreshed)
        #expect(FolderMeta.decode(store.meta).savedAt != nil)
        #expect(FolderMeta.decode(store.meta).displayName == "bob-meetings")
    }

    @Test func staleBookmarkIsResavedExactlyOnce() throws {
        let (bookmark, store) = ready()
        try bookmark.choose(folder)
        store.staleOnce = true
        store.resolution = (folder, true)
        let before = store.bookmarkSaves
        let first = bookmark.resolve()
        #expect(first.refreshed)
        #expect(store.bookmarkSaves == before + 1)
        let second = bookmark.resolve()
        #expect(!second.refreshed)
        #expect(store.bookmarkSaves == before + 1)
    }

    @Test func unresolvableIsLostAndKeepsTheBookmark() throws {
        let (bookmark, store) = ready()
        try bookmark.choose(folder)
        store.resolution = nil
        #expect(bookmark.resolve().state == .lost(.unresolvable))
        #expect(store.bookmark != nil)
    }

    @Test func aFileIsLostAsNotDirectory() throws {
        let (bookmark, store) = ready()
        try bookmark.choose(folder)
        store.directories = []
        #expect(bookmark.resolve().state == .lost(.notDirectory))
    }

    @Test func isNamedAsExpectedIgnoresCapitals() {
        #expect(FolderBookmark.isNamedAsExpected("bob-meetings", expected: "bob-meetings"))
        #expect(FolderBookmark.isNamedAsExpected("Bob-Meetings", expected: "bob-meetings"))
        #expect(FolderBookmark.isNamedAsExpected("/OneDrive/Bob-Meetings", expected: "bob-meetings"))
        #expect(!FolderBookmark.isNamedAsExpected("Meetings", expected: "bob-meetings"))
        #expect(!FolderBookmark.isNamedAsExpected("bob-meetings2", expected: "bob-meetings"))
    }

    @Test func metaDecodesTolerantly() {
        #expect(FolderMeta.decode(Data("{}".utf8)) == FolderMeta(displayName: "OneDrive folder", savedAt: nil))
        let onlyName = FolderMeta.decode(Data(#"{"display_name":"Work"}"#.utf8))
        #expect(onlyName.displayName == "Work")
        #expect(onlyName.savedAt == nil)
        #expect(FolderMeta.decode(Data("not json".utf8)).displayName == "OneDrive folder")
        #expect(FolderMeta.decode(nil).savedAt == nil)
        #expect(FolderMeta.decode(Data(#"{"display_name":"A","saved_at":"2026-12-19T10:00:00Z","extra":1}"#.utf8)).savedAt != nil)
        #expect(FolderMeta.decode(Data(#"{"saved_at":5}"#.utf8)).displayName == "OneDrive folder")
    }

    @Test func chooseBalancesStartAndStopAccessing() throws {
        let (bookmark, store) = ready()
        try bookmark.choose(folder)
        _ = bookmark.resolve()
        #expect(store.starts == store.stops)
        #expect(store.starts >= 1)
    }

    @Test func fileStoreRoundTripsBothFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "folder-bookmark-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FileBookmarkStore(directory: dir)
        #expect(store.loadBookmark() == nil)
        try store.saveBookmark(Data([1, 2, 3]))
        try store.saveMeta(Data("{}".utf8))
        #expect(store.loadBookmark() == Data([1, 2, 3]))
        #expect(store.loadMeta() == Data("{}".utf8))
    }

    @Test func isNamedAsExpectedOnTheInstance() {
        let (bookmark, _) = ready()
        #expect(bookmark.isNamedAsExpected("BOB-MEETINGS", expected: "bob-meetings"))
    }
}
