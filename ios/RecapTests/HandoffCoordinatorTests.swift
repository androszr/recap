import Foundation
import Testing
import UIKit
@testable import Recap

nonisolated final class FakeTarget: HandoffTarget, @unchecked Sendable {
    private let lock = NSLock()
    private var _prepareError: HandoffError?
    private var _writeError: HandoffError?
    private var _written: [String] = []
    private var _prepares = 0
    private var _uploaded = false
    private var _beforeWrite: (@Sendable () -> Void)?

    var prepareError: HandoffError? { get { lock.withLock { _prepareError } } set { lock.withLock { _prepareError = newValue } } }
    var writeError: HandoffError? { get { lock.withLock { _writeError } } set { lock.withLock { _writeError = newValue } } }
    var uploaded: Bool { get { lock.withLock { _uploaded } } set { lock.withLock { _uploaded = newValue } } }
    /// Runs on the writing thread just before a write is attempted.
    var beforeWrite: (@Sendable () -> Void)? { get { lock.withLock { _beforeWrite } } set { lock.withLock { _beforeWrite = newValue } } }
    var written: [String] { lock.withLock { _written } }
    var prepares: Int { lock.withLock { _prepares } }
    var calls: Int { lock.withLock { _prepares + _written.count } }
    let root: URL

    init(root: URL) { self.root = root }

    @MainActor func prepare() throws(HandoffError) -> URL {
        lock.lock(); defer { lock.unlock() }
        _prepares += 1
        if let _prepareError { throw _prepareError }
        return root
    }

    func write(file: String, from source: URL, folder: String, expectedSize: Int64) throws(HandoffError) {
        beforeWrite?()
        lock.lock(); defer { lock.unlock() }
        if let _writeError { throw _writeError }
        _written.append("\(folder)/\(file)")
    }

    func status(folder: String) -> TargetStatus { lock.withLock { _uploaded ? .uploaded : .handedOver } }
    @MainActor func finish() {}
}

nonisolated final class HandoffClock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
}

nonisolated final class HandoffEvents: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [(String, [String: any Sendable])] = []
    func add(_ name: String, _ properties: [String: any Sendable]) { lock.withLock { items.append((name, properties)) } }
    func named(_ name: String) -> [[String: any Sendable]] { lock.withLock { items.filter { $0.0 == name }.map(\.1) } }
    var names: [String] { lock.withLock { items.map(\.0) } }
}

nonisolated final class FlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = true
    var value: Bool { get { lock.withLock { stored } } set { lock.withLock { stored = newValue } } }
}

/// Stands in for UIKit's background task: records ends and lets a test fire the expiration handler.
@MainActor
final class BackgroundSpy {
    var handler: (@MainActor () -> Void)?
    var begun = 0
    var ended: [UIBackgroundTaskIdentifier] = []
    var expireImmediately = false
    private let flag = FlagBox()
    var protectedDataAvailable: Bool {
        get { flag.value }
        set { flag.value = newValue }
    }
    var flagBox: FlagBox { flag }

    func begin(_ onExpiry: @escaping @MainActor () -> Void) -> UIBackgroundTaskIdentifier {
        begun += 1
        handler = onExpiry
        if expireImmediately { onExpiry() }
        return UIBackgroundTaskIdentifier(rawValue: begun)
    }
}

@MainActor
struct HandoffCoordinatorTests {
    private final class Rig {
        let library: URL
        let support: URL
        let center = NotificationCenter()
        let clock = HandoffClock()
        let events = HandoffEvents()
        let target: FakeTarget
        let coordinator: HandoffCoordinator
        let writer: MeetingFolderWriter
        let background = BackgroundSpy()

        init(route: HandoffPolicy.Route = .folder, reports: Bool = false) throws {
            let base = try makeTempRoot()
            library = base.appending(path: "Meetings", directoryHint: .isDirectory)
            support = base.appending(path: "Support", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
            target = FakeTarget(root: base)
            let clock = self.clock
            let events = self.events
            coordinator = HandoffCoordinator(
                target: target, store: HandoffQueueStore(directory: support), libraryRoot: library,
                route: route, reportsUploadStatus: reports, now: { clock.date }, center: center,
                track: { events.add($0, $1) },
                beginBackground: { [background] in background.begin($0) },
                endBackground: { [background] in background.ended.append($0) },
                isProtectedDataAvailable: { [flag = background.flagBox] in flag.value },
                isInBackground: { false })
            writer = MeetingFolderWriter(root: library, notificationCenter: center, clock: { clock.date })
            coordinator.start()
        }

        func stop(_ start: String = "2026-12-19T09:05:03Z", id: UUID = UUID(), revision: Int = 1) throws -> URL {
            try writer.write(audio: MeetingFixture.folder.appending(path: "audio.m4a"),
                             meta: sampleMeta(id: id, startedAt: MeetingFixture.utc(start)), revision: revision)
        }

        func clean() { try? FileManager.default.removeItem(at: library.deletingLastPathComponent()) }
    }

    @Test func noFolderPausesThenFolderChosenHandsOffWithDoneLast() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.prepareError = .noFolder
        let folder = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause == .noFolder)
        #expect(rig.coordinator.entries.count == 1)
        #expect(rig.target.written.isEmpty)

        rig.target.prepareError = nil
        rig.center.post(name: .oneDriveFolderChosen, object: nil)
        await rig.coordinator.settle()
        let name = folder.lastPathComponent
        #expect(rig.target.written == ["\(name)/audio.m4a", "\(name)/meta.json", "\(name)/DONE.json"])
        #expect(rig.coordinator.pause == nil)
        #expect(rig.coordinator.entries.first?.isComplete == true)
    }

    @Test(arguments: [HandoffError.folderLost, .unavailable, .blockedByPolicy])
    func pauseReasonsKeepEntriesAndWriteNothing(error: HandoffError) async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.prepareError = error
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause != nil)
        #expect(rig.coordinator.entries.count == 1)
        #expect(rig.target.written.isEmpty)
    }

    @Test func aWriteRefusedByPolicyPausesToo() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.writeError = .blockedByPolicy
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause == .blockedByPolicy)
        #expect(rig.coordinator.entries.first?.lastError == .blockedByPolicy)
    }

    @Test func transientBacksOffThenRetriesAutomatically() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.writeError = .transient
        _ = try rig.stop()
        await rig.coordinator.settle()
        let entry = try #require(rig.coordinator.entries.first)
        #expect(entry.attempts == 1)
        #expect(entry.nextAttemptAt == rig.clock.date.addingTimeInterval(30))
        #expect(entry.lastError == .transient)
        #expect(rig.coordinator.pause == nil)

        rig.target.writeError = nil
        rig.clock.date = rig.clock.date.addingTimeInterval(29)
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        #expect(rig.target.written.isEmpty)
        #expect(rig.events.named("handoff_retried").isEmpty)

        rig.clock.date = rig.clock.date.addingTimeInterval(2)
        rig.coordinator.kick(.retryTimer)
        await rig.coordinator.settle()
        #expect(rig.target.written.count == 3)
        #expect(rig.events.named("handoff_retried").count == 1)
        #expect(rig.events.named("handoff_retried").first?["trigger"] as? String == "automatic")
    }

    @Test func quotaRetriesLikeTransientAndRecordsItself() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.writeError = .quota
        _ = try rig.stop()
        await rig.coordinator.settle()
        let entry = try #require(rig.coordinator.entries.first)
        #expect(entry.lastError == .quota && entry.attempts == 1)
        #expect(rig.coordinator.pause == nil)
        #expect(rig.events.named("handoff_failed").first?["final"] as? Bool == false)
    }

    @Test func theShareSheetRouteTouchesNothing() async throws {
        let rig = try Rig(route: .shareSheet)
        defer { rig.clean() }
        _ = try rig.stop()
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        #expect(rig.target.calls == 0)
        #expect(rig.coordinator.entries.count == 1)
    }

    @Test func aDeletedMeetingDropsOnlyItsOwnEntries() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.prepareError = .noFolder
        let first = try rig.stop("2026-12-19T09:05:03Z")
        _ = try rig.stop("2026-12-19T10:05:03Z")
        await rig.coordinator.settle()
        #expect(rig.coordinator.entries.count == 2)
        MeetingDeleted(folder: first).post(on: rig.center)
        let remaining = try #require(try rig.library.contentsOfSorted().last)
        #expect(rig.coordinator.entries.map(\.folder) == [remaining])
        #expect(HandoffQueueStore(directory: rig.support).load().entries.count == 1)
    }

    @Test func handedOffIsSentOnceWithRevisionAndAttempts() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        _ = try rig.stop()
        await rig.coordinator.settle()
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        let sent = rig.events.named("meeting_handed_off")
        #expect(sent.count == 1)
        #expect(sent.first?["revision"] as? Int == 1)
        #expect(sent.first?["attempts"] as? Int == 0)
    }

    @Test func aRepeatedForegroundKickWhilePausedDoesNotResendFailure() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.prepareError = .folderLost
        _ = try rig.stop()
        await rig.coordinator.settle()
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        let failed = rig.events.named("handoff_failed")
        #expect(failed.count == 1)
        #expect(failed.first?["reason"] as? String == "folder_lost")
        #expect(failed.first?["final"] as? Bool == true)
    }

    @Test func manyQueuedMeetingsSendOneFailureForThePause() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.target.prepareError = .noFolder
        for hour in 9...11 { _ = try rig.stop("2026-12-19T\(String(format: "%02d", hour)):05:03Z") }
        await rig.coordinator.settle()
        #expect(rig.coordinator.entries.count == 3)
        #expect(rig.coordinator.entries.allSatisfy { $0.lastError == .noFolder })
        #expect(rig.events.named("handoff_failed").count == 1)
        rig.target.prepareError = .folderLost
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        #expect(rig.events.named("handoff_failed").count == 2)
    }

    @Test func aNewerRevisionReplacesAnUnfinishedOlderOne() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        let id = UUID()
        rig.target.prepareError = .noFolder
        let folder = try rig.stop(id: id, revision: 1)
        await rig.coordinator.settle()
        #expect(rig.coordinator.entries.map(\.revision) == [1])
        let failures = rig.events.named("handoff_failed").count

        _ = try rig.stop(id: id, revision: 2)
        await rig.coordinator.settle()
        #expect(rig.coordinator.entries.map(\.revision) == [2])

        rig.target.prepareError = nil
        rig.center.post(name: .oneDriveFolderChosen, object: nil)
        await rig.coordinator.settle()
        let name = folder.lastPathComponent
        #expect(rig.target.written == ["\(name)/audio.m4a", "\(name)/meta.json", "\(name)/DONE.json"])
        #expect(rig.coordinator.entries.count == 1 && rig.coordinator.entries.first?.isComplete == true)
        #expect(rig.events.named("handoff_failed").count == failures)
        #expect(rig.events.named("meeting_handed_off").count == 1)
        #expect(rig.events.named("meeting_handed_off").first?["revision"] as? Int == 2)
    }

    @Test func expiryStopsFurtherFilesAndEndsTheTaskOnce() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.background.expireImmediately = true
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.target.written.isEmpty)
        #expect(rig.coordinator.entries.first?.isComplete == false)
        #expect(rig.background.ended.count == 1)

        rig.background.expireImmediately = false
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        #expect(rig.target.written.count == 3)
        #expect(rig.background.ended.count == 2)
        // A late expiry after the drain finished must not end an id twice.
        rig.background.handler?()
        #expect(rig.background.ended.count == 2)
    }

    @Test func aLockedPhonePausesAsUnavailableAndWritesNothing() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        rig.background.protectedDataAvailable = false
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause == .unavailable)
        #expect(rig.target.calls == 0)
        #expect(rig.events.named("handoff_failed").first?["reason"] as? String == "unavailable")
        #expect(rig.events.named("handoff_failed").first?["final"] as? Bool == false)

        rig.background.protectedDataAvailable = true
        rig.coordinator.kick(.foreground)
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause == nil)
        #expect(rig.target.written.count == 3)
    }

    @Test func aPhoneLockedMidDrainIsUnavailableNotBlockedByPolicy() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        let flag = rig.background.flagBox
        rig.target.writeError = .blockedByPolicy
        rig.target.beforeWrite = { flag.value = false }
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.coordinator.pause == .unavailable)
        let failed = rig.events.named("handoff_failed")
        #expect(failed.count == 1)
        #expect(failed.first?["reason"] as? String == "unavailable")
        #expect(failed.first?["final"] as? Bool == false)
    }

    @Test func aKickDuringAnExpiredDrainDoesNotStartAnotherDrain() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        let coordinator = rig.coordinator
        let background = rig.background
        // Mid-drain, on the writing thread: a presenter kick arrives (a pending rerun), then the system expires the task.
        rig.target.beforeWrite = {
            let done = DispatchSemaphore(value: 0)
            Task { @MainActor in
                coordinator.kick(.presenter)
                background.handler?()
                done.signal()
            }
            done.wait()
        }
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(background.begun == 1)
        #expect(background.ended.count == 1)
        #expect(rig.target.written.count == 1)
        #expect(rig.coordinator.entries.first?.isComplete == false)
    }

    @Test func uploadConfirmationIsSentOnce() async throws {
        let rig = try Rig(reports: true)
        defer { rig.clean() }
        _ = try rig.stop()
        await rig.coordinator.settle()
        #expect(rig.events.named("meeting_upload_confirmed").isEmpty)
        rig.target.uploaded = true
        rig.clock.date = rig.clock.date.addingTimeInterval(20)
        rig.coordinator.kick(.presenter)
        await rig.coordinator.settle()
        rig.coordinator.kick(.presenter)
        await rig.coordinator.settle()
        let sent = rig.events.named("meeting_upload_confirmed")
        #expect(sent.count == 1)
        #expect(sent.first?["latency_s"] as? Int == 20)
    }

    @Test func aLaterRevisionCopiesOnlyTheChangedFileThenDone() async throws {
        let rig = try Rig()
        defer { rig.clean() }
        let folder = try rig.stop()
        await rig.coordinator.settle()
        let name = folder.lastPathComponent
        try Data("{\"schema\":1,\"edited\":true}".utf8).write(to: folder.appending(path: "meta.json"))
        let meta = try DoneManifest.entry(for: folder.appending(path: "meta.json"))
        let audio = try DoneManifest.entry(for: folder.appending(path: "audio.m4a"))
        let manifest = DoneManifest(revision: 2, writtenAt: rig.clock.date, files: [audio, meta])
        try JSONEncoder().encode(manifest).write(to: folder.appending(path: "DONE.json"))
        MeetingRevisionWritten(folder: folder, revision: 2).post(on: rig.center)
        await rig.coordinator.settle()
        #expect(rig.target.written.suffix(2) == ["\(name)/meta.json", "\(name)/DONE.json"])
        #expect(rig.target.written.count == 5)
    }
}

private extension URL {
    func contentsOfSorted() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: path).sorted()
    }
}
