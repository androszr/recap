import Foundation

/// Cleans up the temporary copies made outside the chosen folder. It refuses any path that is not one of ours
/// in the system temporary directory, so it can never touch the OneDrive folder.
nonisolated enum StagingFiles {
    static let prefix = "handoff-"

    static func makeURL() -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory() + prefix + UUID().uuidString + ".partial")
    }

    /// Removes `url` only when, with every `..` and symlink resolved, it is a `handoff-` file directly inside
    /// the temporary directory. Compared by path components, so a sibling like `tmp2` never matches `tmp`.
    static func discard(_ url: URL, temporaryDirectory: URL = URL(fileURLWithPath: NSTemporaryDirectory())) {
        let temporary = temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        guard resolved.deletingLastPathComponent().pathComponents == temporary.pathComponents,
              resolved.lastPathComponent.hasPrefix(prefix) else { return }
        try? FileManager.default.removeItem(at: resolved)
    }
}
