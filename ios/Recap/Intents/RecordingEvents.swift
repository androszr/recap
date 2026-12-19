import Foundation

/// The property dictionaries for the two recording events; no titles, file names or device names.
enum RecordingEvents {
    static func started(source: RecordingSource, languageHint: LanguageHint, locked: Bool, folderChosen: Bool = false) -> [String: any Sendable] {
        ["source": source.rawValue, "language_hint": languageHint.rawValue, "locked": locked, "folder_chosen": folderChosen]
    }

    static func failed(reason: String, source: RecordingSource) -> [String: any Sendable] {
        ["reason": reason, "source": source.rawValue]
    }
}
