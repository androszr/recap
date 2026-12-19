import Foundation

nonisolated enum TargetStatus: Equatable, Sendable { case handedOver, uploading, uploaded }

/// What the coordinator needs from "somewhere to put a meeting". The real one is the chosen OneDrive folder.
nonisolated protocol HandoffTarget: Sendable {
    /// Opens the chosen folder (security scope included) and returns its URL. Pair every call with `finish()`.
    @MainActor @discardableResult func prepare() throws(HandoffError) -> URL
    func write(file: String, from source: URL, folder: String, expectedSize: Int64) throws(HandoffError)
    func status(folder: String) -> TargetStatus
    @MainActor func finish()
    /// The presenter watching the chosen folder; writes made through it do not notify it.
    func useFilePresenter(_ presenter: ChosenFolderPresenter?)
}

nonisolated extension HandoffTarget {
    func useFilePresenter(_ presenter: ChosenFolderPresenter?) {}
}

/// The upload flags the provider keeps on a file; empty when it keeps none.
nonisolated struct UploadValues: Equatable, Sendable {
    var isUploading = false
    var isUploaded = false
}

/// The test seam under `FolderTarget`: every disk touch goes through here. There is no delete.
nonisolated protocol FileSystem: Sendable {
    func createDirectory(at url: URL) throws
    /// Copies `source` to `destination`, replacing a leftover file there in place.
    func copy(from source: URL, to destination: URL) throws
    func move(from source: URL, to destination: URL) throws
    func replace(_ destination: URL, with source: URL) throws
    func exists(_ url: URL) -> Bool
    func size(of url: URL) throws -> Int64
    func uploadValues(of url: URL) -> UploadValues
}

nonisolated struct LocalFileSystem: FileSystem {
    func createDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func copy(from source: URL, to destination: URL) throws {
        let manager = FileManager.default
        if exists(destination) {
            // Copy beside the leftover, outside the chosen folder, and swap it in: nothing is deleted there.
            let staging = StagingFiles.makeURL()
            do {
                try manager.copyItem(at: source, to: staging)
                _ = try manager.replaceItemAt(destination, withItemAt: staging)
            } catch {
                StagingFiles.discard(staging)
                throw error
            }
        } else {
            try manager.copyItem(at: source, to: destination)
        }
    }

    func move(from source: URL, to destination: URL) throws {
        try FileManager.default.moveItem(at: source, to: destination)
    }

    func replace(_ destination: URL, with source: URL) throws {
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: source)
    }

    func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    func size(of url: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))
        return (attributes[.size] as? NSNumber)?.int64Value ?? -1
    }

    func uploadValues(of url: URL) -> UploadValues {
        let values = try? url.resourceValues(forKeys: [.ubiquitousItemIsUploadingKey, .ubiquitousItemIsUploadedKey])
        return UploadValues(isUploading: values?.ubiquitousItemIsUploading ?? false, isUploaded: values?.ubiquitousItemIsUploaded ?? false)
    }
}

/// Writes a meeting into the folder the person chose: each file under a `.partial` name, renamed once whole,
/// inside one file-coordinated write. Never deletes anything there.
nonisolated final class FolderTarget: HandoffTarget, @unchecked Sendable {
    /// Flips with the device spike's "Provider reports upload status" row.
    static let reportsUploadStatus = false

    private let bookmark: FolderBookmark
    private let fileSystem: any FileSystem
    private let reportsUpload: Bool
    private let startAccessing: @Sendable (URL) -> Bool
    private let stopAccessing: @Sendable (URL) -> Void
    private let lock = NSLock()
    private var root: URL?
    private var accessed: URL?
    private var ownPresenter: ChosenFolderPresenter?

    init(
        bookmark: FolderBookmark,
        fileSystem: any FileSystem = LocalFileSystem(),
        reportsUploadStatus: Bool = FolderTarget.reportsUploadStatus,
        startAccessing: @escaping @Sendable (URL) -> Bool = { $0.startAccessingSecurityScopedResource() },
        stopAccessing: @escaping @Sendable (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
    ) {
        self.bookmark = bookmark
        self.fileSystem = fileSystem
        self.reportsUpload = reportsUploadStatus
        self.startAccessing = startAccessing
        self.stopAccessing = stopAccessing
    }

    @MainActor @discardableResult
    func prepare() throws(HandoffError) -> URL {
        finish()
        let url: URL
        switch bookmark.resolve().state {
        case .notChosen: throw .noFolder
        case .lost: throw .folderLost
        case .ready(let resolved, _): url = resolved
        }
        guard startAccessing(url) else { throw .unavailable }
        lock.lock()
        root = url
        accessed = url
        lock.unlock()
        return url
    }

    @MainActor func finish() {
        lock.lock()
        let url = accessed
        accessed = nil
        lock.unlock()
        if let url { stopAccessing(url) }
    }

    func useFilePresenter(_ presenter: ChosenFolderPresenter?) {
        lock.lock()
        ownPresenter = presenter
        lock.unlock()
    }

    private func currentPresenter() -> ChosenFolderPresenter? {
        lock.lock()
        defer { lock.unlock() }
        return ownPresenter
    }

    private func currentRoot() -> URL? {
        lock.lock()
        defer { lock.unlock() }
        return root
    }

    func write(file: String, from source: URL, folder: String, expectedSize: Int64) throws(HandoffError) {
        guard let root = currentRoot() else { throw .unavailable }
        guard
            let destination = ChosenFolderPath.url(root: root, folder: folder, file: file),
            let partial = ChosenFolderPath.url(root: root, folder: folder, file: ChosenFolderPath.partialName(for: file))
        else { throw .transient }

        var failure: HandoffError?
        var coordinationError: NSError?
        // Our own writes go through our presenter's coordinator, so the folder watcher does not kick on them.
        NSFileCoordinator(filePresenter: currentPresenter()).coordinate(writingItemAt: destination, options: .forReplacing, error: &coordinationError) { _ in
            do {
                try fileSystem.createDirectory(at: partial.deletingLastPathComponent())
                try fileSystem.copy(from: source, to: partial)
                guard try fileSystem.size(of: partial) == expectedSize else { throw HandoffError.transient }
                if fileSystem.exists(destination) {
                    try fileSystem.replace(destination, with: partial)
                } else {
                    try fileSystem.move(from: partial, to: destination)
                }
            } catch {
                failure = Self.map(error)
            }
        }
        if let failure { throw failure }
        if let coordinationError { throw Self.map(coordinationError) }
    }

    func status(folder: String) -> TargetStatus {
        guard reportsUpload, let root = currentRoot(),
              let done = ChosenFolderPath.url(root: root, folder: folder, file: MeetingFolder.doneFile) else { return .handedOver }
        let values = fileSystem.uploadValues(of: done)
        if values.isUploaded { return .uploaded }
        return values.isUploading ? .uploading : .handedOver
    }

    /// Permission refusals are the company's rules, a full account is quota, everything else may pass.
    static func map(_ error: Error) -> HandoffError {
        if let known = error as? HandoffError { return known }
        var current: NSError? = error as NSError
        while let ns = current {
            if ns.domain == NSCocoaErrorDomain {
                switch ns.code {
                case CocoaError.fileWriteNoPermission.rawValue, CocoaError.fileReadNoPermission.rawValue: return .blockedByPolicy
                case CocoaError.fileWriteOutOfSpace.rawValue: return .quota
                default: break
                }
            } else if ns.domain == NSPOSIXErrorDomain {
                switch Int32(ns.code) {
                case EACCES, EPERM: return .blockedByPolicy
                case ENOSPC, EDQUOT: return .quota
                default: break
                }
            }
            current = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return .transient
    }
}
