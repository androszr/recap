import Foundation
import Observation
import OSLog
import UIKit

/// Watches the folder we write into, so a change on the OneDrive side (it came back, it synced) re-runs the hand-off.
nonisolated final class ChosenFolderPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let onChange: @Sendable () -> Void

    init(root: URL, onChange: @escaping @Sendable () -> Void) {
        presentedItemURL = root
        presentedItemOperationQueue = OperationQueue()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        self.onChange = onChange
    }

    func presentedItemDidChange() { onChange() }
    func presentedSubitemDidChange(at url: URL) { onChange() }
}

/// Holds the presenter so `deinit` can remove it without touching the main actor.
nonisolated final class PresenterBox: @unchecked Sendable {
    private let lock = NSLock()
    private var presenter: ChosenFolderPresenter?
    private var root: URL?

    /// Registers a presenter for `root` unless one for it is already registered.
    func set(root: URL, onChange: @escaping @Sendable () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        if self.root == root { return }
        if let presenter { NSFileCoordinator.removeFilePresenter(presenter) }
        let next = ChosenFolderPresenter(root: root, onChange: onChange)
        NSFileCoordinator.addFilePresenter(next)
        presenter = next
        self.root = root
    }

    var current: ChosenFolderPresenter? {
        lock.lock()
        defer { lock.unlock() }
        return presenter
    }

    func remove() {
        lock.lock()
        defer { lock.unlock() }
        if let presenter { NSFileCoordinator.removeFilePresenter(presenter) }
        presenter = nil
        root = nil
    }
}

extension Notification.Name {
    /// Posted by `FolderBookmark.choose` after a folder is saved.
    nonisolated static let oneDriveFolderChosen = Notification.Name("recap.oneDriveFolderChosen")
}

/// Copies every stopped meeting into the chosen OneDrive folder, `DONE.json` last, and retries what fails.
@MainActor @Observable
final class HandoffCoordinator {
    enum Trigger: String { case stop, launch, foreground, folderChosen, presenter, retryTimer, userRetry }
    enum PauseReason: String { case noFolder, folderLost, unavailable, blockedByPolicy }

    private static let log = Logger(subsystem: "recap", category: "handoff")
    private static let megabyte: Int64 = 1 << 20
    /// How long a drain that found the phone locked waits before looking again.
    private static let lockedRetry: TimeInterval = 30
    /// How often completed entries are asked whether the provider uploaded them (only with upload reporting).
    private static let uploadPoll: TimeInterval = 60

    private(set) var pause: PauseReason?
    private(set) var entries: [QueueEntry] = []

    @ObservationIgnored private let target: any HandoffTarget
    @ObservationIgnored private let store: HandoffQueueStore
    @ObservationIgnored private let libraryRoot: URL
    @ObservationIgnored private let route: HandoffPolicy.Route
    @ObservationIgnored private let reportsUploadStatus: Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let center: NotificationCenter
    @ObservationIgnored private let track: (String, [String: any Sendable]) -> Void
    @ObservationIgnored private let beginBackground: (@escaping @MainActor () -> Void) -> UIBackgroundTaskIdentifier
    @ObservationIgnored private let endBackground: (UIBackgroundTaskIdentifier) -> Void
    @ObservationIgnored private let isProtectedDataAvailable: () -> Bool
    @ObservationIgnored private let isInBackground: () -> Bool
    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    /// Raised by the background task's expiration handler; `send` and the drain start no new file once it is up.
    @ObservationIgnored private var backgroundExpired = false
    @ObservationIgnored private var extra: [String: JSONValue] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var rerun: Trigger?
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored private let presenterBox = PresenterBox()

    init(
        target: any HandoffTarget,
        store: HandoffQueueStore,
        libraryRoot: URL,
        route: HandoffPolicy.Route = HandoffPolicy.mainRoute,
        reportsUploadStatus: Bool = FolderTarget.reportsUploadStatus,
        now: @escaping () -> Date = Date.init,
        center: NotificationCenter = .default,
        track: @escaping (String, [String: any Sendable]) -> Void = { Analytics.track($0, $1) },
        beginBackground: @escaping (@escaping @MainActor () -> Void) -> UIBackgroundTaskIdentifier = { onExpiry in
            UIApplication.shared.beginBackgroundTask(withName: "recap.handoff", expirationHandler: onExpiry)
        },
        endBackground: @escaping (UIBackgroundTaskIdentifier) -> Void = { UIApplication.shared.endBackgroundTask($0) },
        isProtectedDataAvailable: @escaping () -> Bool = { UIApplication.shared.isProtectedDataAvailable },
        isInBackground: @escaping () -> Bool = { UIApplication.shared.applicationState == .background }
    ) {
        self.target = target
        self.store = store
        self.libraryRoot = libraryRoot
        self.route = route
        self.reportsUploadStatus = reportsUploadStatus
        self.now = now
        self.center = center
        self.track = track
        self.beginBackground = beginBackground
        self.endBackground = endBackground
        self.isProtectedDataAvailable = isProtectedDataAvailable
        self.isInBackground = isInBackground
        let snapshot = store.load()
        entries = snapshot.entries
        extra = snapshot.extra
    }

    deinit {
        presenterBox.remove()
    }

    // MARK: Start

    /// Subscribes to the meeting events, picks up anything written while nobody listened, and runs a first drain.
    func start() {
        guard observers.isEmpty else { return }
        observers.append(center.addObserver(forName: .meetingRevisionWritten, object: nil, queue: nil) { [weak self] note in
            guard let event = MeetingRevisionWritten(note) else { return }
            Self.onMain { self?.enqueue(folder: event.folder, revision: event.revision); self?.kick(.stop) }
        })
        observers.append(center.addObserver(forName: .meetingDeleted, object: nil, queue: nil) { [weak self] note in
            guard let event = MeetingDeleted(note) else { return }
            Self.onMain { self?.drop(folder: event.folder.lastPathComponent) }
        })
        observers.append(center.addObserver(forName: .oneDriveFolderChosen, object: nil, queue: nil) { [weak self] _ in
            Self.onMain { self?.kick(.folderChosen) }
        })
        // A stop while the phone is locked waits for the first unlock.
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: nil) { [weak self] _ in
            Self.onMain { self?.kick(.foreground) }
        })
        reconcile()
        kick(.launch)
    }

    private nonisolated static func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            Task { @MainActor in work() }
        }
    }

    // MARK: Queue

    /// Adds the revision's files, read from its `DONE.json`. A revision already queued is left alone.
    func enqueue(folder: URL, revision: Int) {
        let name = folder.lastPathComponent
        guard !entries.contains(where: { $0.folder == name && $0.revision == revision }) else { return }
        let doneURL = folder.appending(components: MeetingFolder.doneFile)
        guard
            let manifest = try? JSONDecoder().decode(DoneManifest.self, from: Data(contentsOf: doneURL)),
            let done = try? DoneManifest.entry(for: doneURL)
        else {
            Self.log.error("no readable DONE.json for a finished revision; nothing queued")
            return
        }
        // What an earlier revision already copied needs no second copy unless its hash changed since.
        let copied = entries.filter { $0.folder == name && $0.revision < revision }
            .flatMap(\.files).filter { $0.state == .copied && $0.name != MeetingFolder.doneFile }
        let previous = copied.isEmpty ? nil
            : DoneManifest(writtenAt: .distantPast, files: copied.map { .init(name: $0.name, size: $0.size, sha256: $0.sha256) })
        let sizes = Dictionary((manifest.files + [done]).map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        let files = HandoffPlan.files(for: revision, manifest: manifest, previous: previous).compactMap { fileName in
            sizes[fileName].map { QueueFile(name: $0.name, size: $0.size, sha256: $0.sha256) }
        }
        // A newer revision replaces an unfinished older one: what is on disk is already the newer revision's.
        entries.removeAll { $0.folder == name && $0.revision < revision && !$0.isComplete }
        let stamp = now()
        entries.append(QueueEntry(folder: name, revision: revision, files: files, nextAttemptAt: stamp, enqueuedAt: stamp))
        persist()
    }

    /// Queues every meeting folder on disk whose revision the queue has never seen: a stop that happened while the
    /// queue file was unreadable, or before this coordinator listened.
    private func reconcile() {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: libraryRoot, includingPropertiesForKeys: nil) else { return }
        for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        where ChosenFolderPath.isFolderName(folder.lastPathComponent) {
            let doneURL = folder.appending(components: MeetingFolder.doneFile)
            guard let manifest = try? JSONDecoder().decode(DoneManifest.self, from: Data(contentsOf: doneURL)) else { continue }
            enqueue(folder: folder, revision: manifest.revision)
        }
    }

    private func drop(folder: String) {
        guard entries.contains(where: { $0.folder == folder }) else { return }
        entries.removeAll { $0.folder == folder }
        persist()
    }

    private func persist() {
        do { try store.save(QueueSnapshot(entries: entries, extra: extra)) } catch {
            Self.log.error("could not save the hand-off queue: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func update(_ id: String, _ change: (inout QueueEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
        persist()
    }

    // MARK: Reading and retrying (the screens)

    /// The newest revision queued for a meeting folder.
    func entry(for folder: String) -> QueueEntry? {
        entries.filter { $0.folder == folder }.max { $0.revision < $1.revision }
    }

    /// Resets the wait of one meeting's unfinished entries (or all of them with `nil`) and drains now. A drain already
    /// running is reused: the kick only asks it to run once more.
    func retry(folder: String? = nil) {
        for entry in entries where pending(entry) && (folder == nil || entry.folder == folder) {
            let stamp = now()
            update(entry.id) {
                $0.attempts = 0
                $0.nextAttemptAt = stamp
            }
        }
        pause = nil
        track("handoff_retried", ["trigger": "user"])
        kick(.userRetry)
    }

    // MARK: Kick and drain

    /// Asks for one serial drain. A kick during a drain runs it once more afterwards.
    func kick(_ trigger: Trigger) {
        if running != nil {
            rerun = trigger
            return
        }
        running = Task { [weak self] in
            var next: Trigger? = trigger
            while let current = next, let self {
                self.rerun = nil
                self.backgroundExpired = false
                await self.drain(current)
                // After an expiry no second drain starts in this kick; the next foreground, unlock or launch kick resumes.
                next = self.backgroundExpired ? nil : self.rerun
            }
            self?.running = nil
        }
    }

    /// Resolves when no drain is running. For tests and for a caller that must know the pass is over.
    func settle() async {
        while let task = running { await task.value }
    }

    private func pending(_ entry: QueueEntry) -> Bool { !entry.isComplete }

    private func drain(_ trigger: Trigger) async {
        // The share-sheet route queues but never copies; the person sends from the share button.
        if route == .shareSheet { return }
        let due = entries.filter { pending($0) && $0.nextAttemptAt <= now() }
        let unconfirmed = reportsUploadStatus ? entries.filter { $0.isComplete && $0.uploadedAt == nil } : []
        if due.isEmpty && unconfirmed.isEmpty {
            if !entries.contains(where: { pending($0) }) { pause = nil }
            scheduleWake()
            return
        }
        if !isProtectedDataAvailable() {
            // Locked: a refused write would read as the company's rules. Wait for the unlock instead.
            enterPause(for: .unavailable)
            scheduleWake(after: Self.lockedRetry)
            return
        }
        backgroundExpired = false
        backgroundTask = beginBackground { [weak self] in
            self?.backgroundExpired = true
            self?.endBackgroundIfNeeded()
        }
        // An expiry delivered before `beginBackground` returned finds no id to end yet.
        if backgroundExpired { endBackgroundIfNeeded() }
        // No task from the system while in the background means no time to work with.
        if backgroundTask == .invalid && !backgroundExpired && isInBackground() { backgroundExpired = true }
        defer { endBackgroundIfNeeded() }

        let target = self.target
        do throws(HandoffError) {
            let root = try target.prepare()
            presenterBox.set(root: root) { [weak self] in Self.onMain { self?.kick(.presenter) } }
            target.useFilePresenter(presenterBox.current)
        } catch {
            enterPause(for: error)
            return
        }
        defer { target.finish() }

        for id in due.sorted(by: Self.order).map(\.id) {
            if backgroundExpired { return }
            guard await send(id) else { return }
        }
        if backgroundExpired { return }
        pause = nil
        confirmUploads()
        scheduleWake()
    }

    private func endBackgroundIfNeeded() {
        guard backgroundTask != .invalid else { return }
        let task = backgroundTask
        backgroundTask = .invalid
        endBackground(task)
    }

    private nonisolated static func order(_ a: QueueEntry, _ b: QueueEntry) -> Bool {
        (a.enqueuedAt ?? .distantPast, a.revision) < (b.enqueuedAt ?? .distantPast, b.revision)
    }

    private nonisolated static func off<T: Sendable>(_ work: @escaping @Sendable () throws(HandoffError) -> T) async -> Result<T, HandoffError> {
        await Task.detached { () -> Result<T, HandoffError> in
            do throws(HandoffError) { return .success(try work()) } catch { return .failure(error) }
        }.value
    }

    /// Copies one entry file by file. False when the whole list has to stop.
    private func send(_ id: String) async -> Bool {
        guard let first = entries.first(where: { $0.id == id }) else { return true }
        if first.attempts >= 1 { track("handoff_retried", ["trigger": "automatic"]) }
        let target = self.target
        // A folder or file name no phone build writes cannot be copied; it would only be retried for ever.
        if !ChosenFolderPath.isFolderName(first.folder) || first.files.contains(where: { !MeetingFolder.phoneFiles.contains($0.name) }) {
            Self.log.error("a queued entry names a folder or file this build never writes; dropped")
            entries.removeAll { $0.id == id }
            persist()
            return true
        }
        while !backgroundExpired, let entry = entries.first(where: { $0.id == id }), let file = HandoffPlan.nextFile(entry) {
            let source = libraryRoot.appending(components: entry.folder, file.name)
            let folder = entry.folder
            let result = await Self.off { () throws(HandoffError) -> Bool in
                try target.write(file: file.name, from: source, folder: folder, expectedSize: file.size)
                return true
            }
            switch result {
            case .success:
                update(id) { entry in
                    if let index = entry.files.firstIndex(where: { $0.name == file.name }) { entry.files[index].state = .copied }
                    entry.lastError = nil
                    if entry.isComplete { entry.handedOffAt = now() }
                }
                if let done = entries.first(where: { $0.id == id }), done.isComplete { reportHandedOff(done) }
            case .failure(let raw):
                // A write refused because the phone locked mid-drain is not the company's rules.
                let error: HandoffError = raw == .blockedByPolicy && !isProtectedDataAvailable() ? .unavailable : raw
                if error.isPause {
                    enterPause(for: error)
                    return false
                }
                let attempts = entry.attempts + 1
                let stamp = now()
                update(id) { entry in
                    entry.attempts = attempts
                    entry.nextAttemptAt = stamp.addingTimeInterval(RetryPolicy.delay(attempt: attempts))
                    entry.lastError = error
                }
                track("handoff_failed", ["reason": error.rawValue, "attempt": attempts, "final": error.isFinal])
                return true
            }
        }
        return true
    }

    private func reportHandedOff(_ entry: QueueEntry) {
        let latency = entry.enqueuedAt.map { Int(now().timeIntervalSince($0)) } ?? 0
        let bytes = entry.files.reduce(Int64(0)) { $0 + max($1.size, 0) }
        track("meeting_handed_off", [
            "revision": entry.revision,
            "latency_s": max(latency, 0),
            "size_mb": Int(bytes / Self.megabyte),
            "attempts": entry.attempts,
        ])
    }

    /// With upload reporting on: stamp a completed entry once the provider says its `DONE.json` went up.
    private func confirmUploads() {
        guard reportsUploadStatus else { return }
        let target = self.target
        for entry in entries where entry.isComplete && entry.uploadedAt == nil {
            guard target.status(folder: entry.folder) == .uploaded else { continue }
            let stamp = now()
            update(entry.id) { $0.uploadedAt = stamp }
            let latency = entry.handedOffAt.map { Int(stamp.timeIntervalSince($0)) } ?? 0
            track("meeting_upload_confirmed", ["latency_s": max(latency, 0)])
        }
    }

    /// A pause keeps every entry and writes nothing. `handoff_failed` goes out once per pause transition.
    private func enterPause(for error: HandoffError) {
        let reason: PauseReason
        switch error {
        case .noFolder: reason = .noFolder
        case .folderLost: reason = .folderLost
        case .blockedByPolicy: reason = .blockedByPolicy
        default: reason = .unavailable
        }
        for entry in entries where pending(entry) && entry.lastError != error {
            update(entry.id) { $0.lastError = error }
        }
        guard pause != reason else { return }
        pause = reason
        let attempt = entries.filter { pending($0) }.map(\.attempts).max() ?? 0
        track("handoff_failed", ["reason": error.rawValue, "attempt": attempt, "final": error.isFinal])
    }

    /// One wake-up for the earliest retry (or upload check) while the app lives. A pause waits for a kick instead.
    private func scheduleWake(after fixed: TimeInterval? = nil) {
        wake?.cancel()
        wake = nil
        if let fixed {
            wake = Task { [weak self] in
                try? await Task.sleep(for: .seconds(fixed))
                guard !Task.isCancelled else { return }
                self?.kick(.retryTimer)
            }
            return
        }
        guard pause == nil, route != .shareSheet else { return }
        let stamp = now()
        var times = entries.filter { pending($0) && $0.nextAttemptAt > stamp }.map(\.nextAttemptAt)
        if reportsUploadStatus, entries.contains(where: { $0.isComplete && $0.uploadedAt == nil }) {
            times.append(stamp.addingTimeInterval(Self.uploadPoll))
        }
        guard let earliest = times.min() else { return }
        let seconds = max(earliest.timeIntervalSince(stamp), 1)
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.kick(.retryTimer)
        }
    }
}
