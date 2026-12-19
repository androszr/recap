import Foundation

/// The seam between the meeting writer and the disk, so tests can watch the order of writes and fail one.
nonisolated protocol MeetingFileSystem: Sendable {
    func createDirectory(at url: URL) throws
    func writeAtomically(_ data: Data, to url: URL) throws
    func copyAtomically(from source: URL, to url: URL) throws
    func removeItem(at url: URL) throws
    func contentsOfDirectory(at url: URL) throws -> [URL]
    func fileExists(at url: URL) -> Bool
}

/// Each write goes to `.<name>.tmp` in the target's own folder, then replaces the target, so it lands whole or not at all.
nonisolated struct LiveMeetingFileSystem: MeetingFileSystem {
    func createDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func writeAtomically(_ data: Data, to url: URL) throws {
        let temp = tempURL(for: url)
        try data.write(to: temp)
        try install(temp, at: url)
    }

    func copyAtomically(from source: URL, to url: URL) throws {
        let temp = tempURL(for: url)
        try? FileManager.default.removeItem(at: temp)
        try FileManager.default.copyItem(at: source, to: temp)
        try install(temp, at: url)
    }

    func removeItem(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    func contentsOfDirectory(at url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
    }

    func fileExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private func tempURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).tmp")
    }

    private func install(_ temp: URL, at url: URL) throws {
        if fileExists(at: url) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
        } else {
            try FileManager.default.moveItem(at: temp, to: url)
        }
    }
}
