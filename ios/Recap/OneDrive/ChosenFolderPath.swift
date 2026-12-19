import Foundation

/// Why a hand-off step failed. The raw value is what the queue file and the analytics event carry.
nonisolated enum HandoffError: String, Error, Sendable, Equatable, CaseIterable {
    case noFolder = "no_folder"
    case folderLost = "folder_lost"
    case unavailable
    case blockedByPolicy = "blocked_by_policy"
    case quota
    case transient

    /// Failures that stop the whole list until something changes; the rest back off per entry.
    var isPause: Bool {
        switch self {
        case .noFolder, .folderLost, .unavailable, .blockedByPolicy: true
        case .quota, .transient: false
        }
    }

    /// The failures only the person can mend.
    var isFinal: Bool {
        switch self {
        case .noFolder, .folderLost, .blockedByPolicy: true
        case .unavailable, .quota, .transient: false
        }
    }
}

/// The only way to build a destination inside the chosen OneDrive folder. Confinement is checked by path
/// components after symlinks are resolved on both sides, never by string prefix (`bob-meetings2` is refused).
nonisolated enum ChosenFolderPath {
    static func isFolderName(_ name: String) -> Bool {
        name.wholeMatch(of: /\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}Z_[0-9a-f]{8}/) != nil
    }

    /// `.audio.m4a.partial` and friends: the temporary name a file has while it is being copied.
    static func partialName(for file: String) -> String { "." + file + ".partial" }

    static func isAllowed(file: String) -> Bool {
        if MeetingFolder.phoneFiles.contains(file) { return true }
        guard file.hasPrefix("."), file.hasSuffix(".partial") else { return false }
        let inner = String(file.dropFirst().dropLast(".partial".count))
        return MeetingFolder.phoneFiles.contains(inner)
    }

    static func url(root: URL, folder: String, file: String) -> URL? {
        guard isFolderName(folder) else { return nil }
        guard isAllowed(file: file) else { return nil }
        let resolvedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        // The folder is resolved on its own first: a symlink stands for its target only while the folder exists,
        // and resolving a path whose last component is missing leaves the symlink in place.
        let resolvedFolder = resolvedRoot
            .appending(path: folder, directoryHint: .isDirectory)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let candidate = resolvedFolder
            .appending(path: file, directoryHint: .notDirectory)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let rootParts = resolvedRoot.pathComponents
        guard Array(resolvedFolder.pathComponents.prefix(rootParts.count)) == rootParts,
              resolvedFolder.pathComponents.count > rootParts.count else { return nil }
        let parts = candidate.pathComponents
        guard parts.count > rootParts.count, Array(parts.prefix(rootParts.count)) == rootParts else { return nil }
        return candidate
    }
}
