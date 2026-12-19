import Foundation

/// What the share sheet receives for one meeting: the whole folder (or one zip of it) or just the audio.
/// The source is always the phone's own library copy, never a path inside the chosen OneDrive folder.
nonisolated enum MeetingShareItems {
    enum What: String, Sendable { case folder, zip, audio }

    enum ShareError: Error, Equatable { case outsideLibrary, missingAudio, zipFailed }

    /// `tmp/share/`, where the zip for a sheet lives until the sheet closes (and at the next launch).
    static func shareDirectory(temporaryRoot: URL = FileManager.default.temporaryDirectory) -> URL {
        temporaryRoot.appending(path: "share", directoryHint: .isDirectory)
    }

    /// - `whole && !asZip`: the folder URL. `whole && asZip`: one `<folder>.zip` in `tmp/share/`. `!whole`: `audio.m4a`.
    /// A folder that is not a direct child of the library root is refused.
    static func items(
        for folder: URL,
        whole: Bool,
        asZip: Bool,
        libraryRoot: URL = MeetingFolder.meetingsRoot(),
        temporaryRoot: URL = FileManager.default.temporaryDirectory
    ) throws -> (urls: [URL], what: What) {
        let source = folder.resolvingSymlinksInPath()
        let root = libraryRoot.resolvingSymlinksInPath()
        guard source.deletingLastPathComponent().pathComponents == root.pathComponents,
              !source.lastPathComponent.hasPrefix("."), !source.lastPathComponent.isEmpty else {
            throw ShareError.outsideLibrary
        }
        if !whole {
            let audio = source.appending(path: MeetingFolder.audioFile)
            guard FileManager.default.fileExists(atPath: audio.path) else { throw ShareError.missingAudio }
            return ([audio], .audio)
        }
        if !asZip { return ([source], .folder) }
        return ([try zip(of: source, temporaryRoot: temporaryRoot)], .zip)
    }

    /// The system zips the folder for the duration of the coordinator's block and deletes it after, so the copy
    /// happens inside the block.
    private static func zip(of source: URL, temporaryRoot: URL) throws -> URL {
        let directory = shareDirectory(temporaryRoot: temporaryRoot)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appending(path: source.lastPathComponent + ".zip")
        try? FileManager.default.removeItem(at: destination)
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .forUploading, error: &coordinationError) { zipped in
            do { try FileManager.default.copyItem(at: zipped, to: destination) } catch { copyError = error }
        }
        if coordinationError != nil || copyError != nil || !FileManager.default.fileExists(atPath: destination.path) {
            throw ShareError.zipFailed
        }
        return destination
    }

    /// Removes everything in `tmp/share/`, so meeting audio never piles up in temp.
    static func purgeTemporary(temporaryRoot: URL = FileManager.default.temporaryDirectory) {
        let directory = shareDirectory(temporaryRoot: temporaryRoot)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return }
        for name in names { try? FileManager.default.removeItem(at: directory.appending(path: name)) }
    }
}
