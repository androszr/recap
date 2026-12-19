import Foundation

/// Naming and the fixed file names of a meeting folder.
nonisolated enum MeetingFolder {
    static let audioFile = "audio.m4a"
    static let metaFile = "meta.json"
    static let doneFile = "DONE.json"
    /// What the phone writes. Anything else in a folder belongs to the Mac.
    static let phoneFiles: Set<String> = [audioFile, metaFile, doneFile]
    static let macOwnedNames: Set<String> = ["PROCESSED.json", "transcript.md", "transcript.json", "transcript.txt"]

    /// `2026-12-19T09-05-03Z_abcdef12`: sorts by UTC start time; the uuid part keeps same-second meetings apart.
    static func name(startedAt: Date, id: UUID) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss'Z'"
        let tag = id.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8)
        return formatter.string(from: startedAt) + "_" + tag
    }

    static func meetingsRoot(in fileManager: FileManager = .default) -> URL {
        let support = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fileManager.temporaryDirectory
        return support.appending(path: "Meetings", directoryHint: .isDirectory)
    }
}
