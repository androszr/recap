import Foundation
import Observation

/// What the screens read and the picker writes. The only place the three `onedrive_folder_*` events are sent.
@Observable
final class OneDriveFolderModel {
    enum ChoiceSource: String { case onboarding, settings, banner }

    static let fallbackName = "bob-meetings"

    private(set) var state: FolderBookmark.State = .notChosen
    /// Set when the picked folder is not the expected one; cleared by `useAnyway` / `chooseAgain`.
    private(set) var pendingNameQuestion: String?
    /// Flips on every successful choice, to drive the success haptic.
    private(set) var choiceCount = 0
    private(set) var lastPickFailed = false
    let expectedName: String

    @ObservationIgnored private let bookmark: FolderBookmark
    @ObservationIgnored private let track: (String, [String: any Sendable]) -> Void
    @ObservationIgnored private var wasLost = false

    init(
        bookmark: FolderBookmark,
        expectedName: String = OneDriveFolderModel.fallbackName,
        track: @escaping (String, [String: any Sendable]) -> Void = { Analytics.track($0, $1) }
    ) {
        self.bookmark = bookmark
        self.expectedName = expectedName.isEmpty ? Self.fallbackName : expectedName
        self.track = track
    }

    /// Resolve on launch and on every foreground.
    func refresh() {
        let result = bookmark.resolve()
        state = result.state
        if result.refreshed { track("onedrive_folder_refreshed", [:]) }
        if case .lost(let reason) = result.state {
            if !wasLost { track("onedrive_folder_lost", ["reason": reason.rawValue]) }
            wasLost = true
        } else {
            wasLost = false
        }
    }

    func pick(_ url: URL, source: ChoiceSource) {
        do { try bookmark.choose(url) } catch {
            lastPickFailed = true
            return
        }
        lastPickFailed = false
        let resolved = bookmark.resolve()
        state = resolved.state
        if resolved.refreshed { track("onedrive_folder_refreshed", [:]) }
        wasLost = false
        choiceCount += 1
        let named = bookmark.isNamedAsExpected(url.lastPathComponent, expected: expectedName)
        track("onedrive_folder_chosen", ["source": source.rawValue, "named_bob_meetings": named])
        if !named { pendingNameQuestion = OneDriveSectionState.nameQuestion(folder: url.lastPathComponent, expected: expectedName) }
    }

    /// A cancelled picker clears the last failure line; the saved folder stays.
    func clearPickFailure() { lastPickFailed = false }

    func useAnyway() { pendingNameQuestion = nil }

    /// Only dismisses the question; the view reopens the picker once the dialog is gone.
    func chooseAgain() { pendingNameQuestion = nil }

    /// A model that touches nothing real, for previews and screen checks.
    /// One shared instance, so a body re-evaluation never builds a new one; real use injects the real model.
    static func inert() -> OneDriveFolderModel { inertShared }

    private static let inertShared: OneDriveFolderModel = {
        OneDriveFolderModel(
            bookmark: FolderBookmark(store: NullBookmarkStore()),
            track: { _, _ in })
    }()
}

/// Persists nothing and resolves nothing: the store behind `OneDriveFolderModel.inert()`.
struct NullBookmarkStore: BookmarkStore {
    func loadBookmark() -> Data? { nil }
    func saveBookmark(_ data: Data) throws {}
    func loadMeta() -> Data? { nil }
    func saveMeta(_ data: Data) throws {}
    func makeBookmark(for url: URL) throws -> Data { throw CocoaError(.fileWriteUnknown) }
    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) { throw CocoaError(.fileReadUnknown) }
    func isDirectory(_ url: URL) -> Bool { false }
    func startAccessing(_ url: URL) -> Bool { false }
    func stopAccessing(_ url: URL) {}
}
