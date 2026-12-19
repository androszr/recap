#if DEBUG
import Foundation

enum SpikeError: Error, Equatable { case outsideSpike, noFolder, accessDenied }

/// Where the spike may write: `_spike/` inside the folder the person picked, and nowhere else.
nonisolated enum SpikePaths {
    static let folderName = "_spike"

    static func spikeRoot(in chosen: URL) -> URL {
        chosen.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// `2026-12-19T12-00-00Z_1a2b3c4d`, the same shape as `MeetingFolder`.
    static func runFolderName(date: Date, id: UUID) -> String {
        MeetingFolder.name(startedAt: date, id: id)
    }

    /// Returns `url` only when it sits under `chosen/_spike` once `..` and symlinks are resolved.
    static func confined(_ url: URL, to chosen: URL) throws -> URL {
        if url.pathComponents.contains("..") { throw SpikeError.outsideSpike }
        let root = resolved(spikeRoot(in: chosen)).pathComponents
        // `_spike` itself must not be a link leading out of the chosen folder.
        let base = resolved(chosen).pathComponents
        guard root == base + [folderName] else { throw SpikeError.outsideSpike }
        let target = resolved(url)
        let parts = target.pathComponents
        guard parts.count >= root.count, Array(parts.prefix(root.count)) == root else { throw SpikeError.outsideSpike }
        return target
    }

    /// Symlinks resolved through the deepest part that exists, then the not-yet-created tail appended.
    private static func resolved(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        var tail: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            tail.insert(existing.lastPathComponent, at: 0)
            existing = existing.deletingLastPathComponent()
        }
        var result = existing.resolvingSymlinksInPath()
        for part in tail { result.append(path: part) }
        return result
    }
}
#endif
