#if DEBUG
import Foundation
import Observation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The OneDrive folder test: pick a folder, keep it across launches, write a big file after a locked stop,
/// watch the provider's upload flags, and clean up. Everything it writes lives in `<chosen>/_spike/`.
@Observable
final class OneDriveSpike {
    static let shared = OneDriveSpike()
    static let armKey = "spike.armWriteAfterStop"
    nonisolated static let fileName = "spike-50mb.bin"

    private(set) var folderName = "No folder chosen"
    private(set) var status: SpikeUploadStatus = .notReported
    private(set) var log: [String] = []
    private(set) var lastRun: URL?
    var isArmed: Bool {
        // Reading the revision makes the toggle redraw when an armed write disarms it.
        get { _ = armedRevision; return UserDefaults.standard.object(forKey: Self.armKey) as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: Self.armKey); armedRevision += 1 }
    }
    private(set) var armedRevision = 0

    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private var pollTask: Task<Void, Never>?

    nonisolated init() {}

    static var bookmarkURL: URL {
        let support = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return support.appending(path: "spike-bookmark.data")
    }

    func note(_ line: String) {
        log.append("\(Date.now.formatted(.dateTime.hour().minute(.twoDigits).second(.twoDigits)))  \(line)")
    }

    // MARK: Choose and resolve

    /// Called with the URL the picker returns. iOS has no security-scoped bookmark option; the bookmark is made with `[]` while access is open.
    func didPick(_ url: URL) {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            try data.write(to: Self.bookmarkURL, options: .atomic)
            folderName = url.lastPathComponent
            note("Chose \(url.lastPathComponent)")
        } catch {
            note("Could not keep the folder: \(error.localizedDescription)")
        }
    }

    /// Reads the saved bookmark. Missing file means no folder; stale is re-saved; failure is logged as lost.
    func resolveChosen() -> URL? {
        guard let data = try? Data(contentsOf: Self.bookmarkURL) else {
            folderName = "No folder chosen"
            return nil
        }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            folderName = url.lastPathComponent
            if stale {
                let opened = url.startAccessingSecurityScopedResource()
                defer { if opened { url.stopAccessingSecurityScopedResource() } }
                if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                    try? fresh.write(to: Self.bookmarkURL, options: .atomic)
                    note("Bookmark was stale; saved again")
                }
            }
            return url
        } catch {
            folderName = "Folder lost"
            note("Folder lost: \(error.localizedDescription)")
            return nil
        }
    }

    func resolve() {
        if let url = resolveChosen() { note("Resolved \(url.lastPathComponent)") } else { note("Resolve: \(folderName)") }
    }

    // MARK: Write and clean up

    /// Writes `_spike/<run>/spike-50mb.bin`, then `DONE.json` last, each under a file coordinator.
    @discardableResult
    nonisolated func write(into chosen: URL, byteCount: Int = 50 * 1_048_576, now: Date, id: UUID) throws -> URL {
        let opened = chosen.startAccessingSecurityScopedResource()
        defer { if opened { chosen.stopAccessingSecurityScopedResource() } }

        let run = try SpikePaths.confined(SpikePaths.spikeRoot(in: chosen).appending(path: SpikePaths.runFolderName(date: now, id: id), directoryHint: .isDirectory), to: chosen)
        try coordinatedWrite(at: run) { try FileManager.default.createDirectory(at: $0, withIntermediateDirectories: true) }

        let bin = try SpikePaths.confined(run.appending(path: Self.fileName), to: chosen)
        try coordinatedWrite(at: bin) { url in
            FileManager.default.createFile(atPath: url.path, contents: nil)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            // One random MiB repeated, so a provider cannot shrink it by compression.
            var generator = SystemRandomNumberGenerator()
            var bytes = [UInt8](repeating: 0, count: 1_048_576)
            for index in stride(from: 0, to: bytes.count, by: 8) {
                var word = generator.next()
                for offset in 0..<8 { bytes[index + offset] = UInt8(truncatingIfNeeded: word); word >>= 8 }
            }
            let block = Data(bytes)
            var remaining = byteCount
            while remaining > 0 {
                let piece = min(remaining, block.count)
                try handle.write(contentsOf: block.prefix(piece))
                remaining -= piece
            }
        }

        let manifest: [String: Any] = [
            "schema": 1,
            "written_at": ISO8601DateFormatter().string(from: now),
            "files": [["name": Self.fileName, "size": byteCount]],
        ]
        let done = try SpikePaths.confined(run.appending(path: "DONE.json"), to: chosen)
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        try coordinatedWrite(at: done) { try data.write(to: $0, options: .atomic) }
        return run
    }

    /// Deletes `_spike` and nothing else.
    nonisolated func cleanUp(in chosen: URL) throws {
        let opened = chosen.startAccessingSecurityScopedResource()
        defer { if opened { chosen.stopAccessingSecurityScopedResource() } }
        let root = SpikePaths.spikeRoot(in: chosen)
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        let target = try SpikePaths.confined(root, to: chosen)
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forDeleting, error: &coordinationError) { url in
            do { try FileManager.default.removeItem(at: url) } catch { failure = error }
        }
        if let failure { throw failure }
        if let coordinationError { throw coordinationError }
    }

    nonisolated private func coordinatedWrite(at url: URL, _ body: (URL) throws -> Void) throws {
        var failure: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { target in
            do { try body(target) } catch { failure = error }
        }
        if let failure { throw failure }
        if let coordinationError { throw coordinationError }
    }

    // MARK: Buttons

    func writeNow() {
        guard let chosen = resolveChosen() else { note("Choose a folder first"); return }
        runWrite(chosen: chosen)
    }

    private func runWrite(chosen: URL) {
        note("Writing 50 MB")
        // The coordinated write runs off the main actor; only the log and the poll hop back.
        Task { [weak self] in
            let outcome = await Task.detached { () -> Result<URL, Error> in
                let opened = chosen.startAccessingSecurityScopedResource()
                defer { if opened { chosen.stopAccessingSecurityScopedResource() } }
                return Result { try OneDriveSpike().write(into: chosen, now: Date(), id: UUID()) }
            }.value
            guard let self else { return }
            switch outcome {
            case .success(let run):
                lastRun = run
                note("Wrote \(run.lastPathComponent), DONE.json last")
                startPolling(chosen: chosen, run: run)
            case .failure(let error):
                note("Write failed: \(error.localizedDescription)")
            }
        }
    }

    func cleanUpNow() {
        guard let chosen = resolveChosen() else { note("Choose a folder first"); return }
        pollTask?.cancel()
        Task { [weak self] in
            let outcome = await Task.detached { Result { try OneDriveSpike().cleanUp(in: chosen) } }.value
            guard let self else { return }
            switch outcome {
            case .success: lastRun = nil; note("Cleaned up _spike")
            case .failure(let error): note("Clean up failed: \(error.localizedDescription)")
            }
        }
    }

    /// Subscribes to the real recorder's finished-meeting note; writes once when armed, then disarms.
    func observeStops() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .meetingRevisionWritten, object: nil, queue: .main) { [weak self] note in
            guard MeetingRevisionWritten(note) != nil else { return }
            MainActor.assumeIsolated {
                guard let self, self.isArmed else { return }
                self.isArmed = false
                self.note("Stop seen; writing now")
                if let chosen = self.resolveChosen() { self.runWrite(chosen: chosen) } else { self.note("Armed write failed: folder not available while locked") }
            }
        }
    }

    // MARK: Upload status

    func startPolling(chosen: URL, run: URL) {
        pollTask?.cancel()
        // The 50 MB file is what has to arrive; DONE.json is written last and counted too.
        let files = [run.appending(path: Self.fileName), run.appending(path: "DONE.json")]
        let began = ContinuousClock.now
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let opened = chosen.startAccessingSecurityScopedResource()
                let read = Result { try files.map { try $0.resourceValues(forKeys: [.ubiquitousItemIsUploadingKey, .ubiquitousItemIsUploadedKey]) } }
                if opened { chosen.stopAccessingSecurityScopedResource() }
                let elapsed = ContinuousClock.now - began
                var status = SpikeUploadStatus.notReported
                switch read {
                case .success(let values):
                    status = SpikeUploadStatus.combined(values.map { SpikeUploadStatus.from(isUploading: $0.ubiquitousItemIsUploading, isUploaded: $0.ubiquitousItemIsUploaded) })
                    self?.status = status
                    self?.note("Upload: \(status)  after \(elapsed.formatted(.time(pattern: .minuteSecond)))")
                case .failure(let error):
                    self?.note("Upload: read failed: \(error.localizedDescription)  after \(elapsed.formatted(.time(pattern: .minuteSecond)))")
                }
                if status == .uploaded || elapsed > .seconds(3600) { break }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    // MARK: Share test

    /// A tmp folder with `hello.txt` and `DONE.json`, zipped by a coordinated read for the share sheet.
    func makeShareItem() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "spike-share-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: folder.appending(path: "hello.txt"))
        try Data("{\"schema\":1}".utf8).write(to: folder.appending(path: "DONE.json"))
        var zipped: URL?
        var failure: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &failure) { zip in
            let copy = FileManager.default.temporaryDirectory.appending(path: "\(folder.lastPathComponent).zip")
            try? FileManager.default.removeItem(at: copy)
            if (try? FileManager.default.copyItem(at: zip, to: copy)) != nil { zipped = copy }
        }
        if let failure { throw failure }
        guard let zipped else { throw SpikeError.noFolder }
        return zipped
    }
}

/// The system folder picker.
struct SpikeFolderPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}
#endif
