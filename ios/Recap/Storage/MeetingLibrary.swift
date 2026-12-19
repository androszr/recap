import Foundation
import Observation
import OSLog

/// Posted after a meeting folder is removed, so the hand-off drops anything queued for it.
nonisolated struct MeetingDeleted: Sendable, Equatable {
    let folder: URL

    init(folder: URL) { self.folder = folder }

    func post(on center: NotificationCenter = .default) {
        center.post(name: .meetingDeleted, object: self)
    }

    init?(_ notification: Notification) {
        guard notification.name == .meetingDeleted, let value = notification.object as? MeetingDeleted else { return nil }
        self = value
    }
}

extension Notification.Name {
    nonisolated static let meetingDeleted = Notification.Name("recap.meetingDeleted")
}

nonisolated struct StoredMeeting: Equatable, Identifiable, Sendable {
    let folder: URL
    let meta: MeetingMeta
    let manifest: DoneManifest
    var id: URL { folder }
}

nonisolated struct MeetingDay: Equatable, Identifiable, Sendable {
    let day: Date
    let meetings: [StoredMeeting]
    var id: Date { day }
}

/// The phone's complete meetings, newest first and grouped by day. Incomplete folders are left for recovery.
@Observable
@MainActor
final class MeetingLibrary {
    private(set) var meetings: [StoredMeeting] = []
    private(set) var days: [MeetingDay] = []

    @ObservationIgnored private let root: URL
    @ObservationIgnored private let fileSystem: any MeetingFileSystem
    @ObservationIgnored private let notificationCenter: NotificationCenter
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let log = Logger(subsystem: "recap", category: "library")

    init(
        root: URL = MeetingFolder.meetingsRoot(),
        fileSystem: any MeetingFileSystem = LiveMeetingFileSystem(),
        notificationCenter: NotificationCenter = .default,
        calendar: Calendar = .current
    ) {
        self.root = root
        self.fileSystem = fileSystem
        self.notificationCenter = notificationCenter
        self.calendar = calendar
    }

    func reload() {
        let folders = (try? fileSystem.contentsOfDirectory(at: root)) ?? []
        var found: [StoredMeeting] = []
        for folder in folders where !folder.lastPathComponent.hasPrefix(".") {
            let doneURL = folder.appending(path: MeetingFolder.doneFile)
            let metaURL = folder.appending(path: MeetingFolder.metaFile)
            guard fileSystem.fileExists(at: doneURL), fileSystem.fileExists(at: metaURL) else { continue }
            do {
                let manifest = try JSONDecoder().decode(DoneManifest.self, from: Data(contentsOf: doneURL))
                let meta = try JSONDecoder().decode(MeetingMeta.self, from: Data(contentsOf: metaURL))
                found.append(StoredMeeting(folder: folder, meta: meta, manifest: manifest))
            } catch {
                log.error("skipping \(folder.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
        found.sort {
            $0.meta.startedAt != $1.meta.startedAt
                ? $0.meta.startedAt > $1.meta.startedAt
                : $0.folder.lastPathComponent > $1.folder.lastPathComponent
        }
        meetings = found

        var grouped: [MeetingDay] = []
        for meeting in found {
            let day = calendar.startOfDay(for: meeting.meta.startedAt)
            if let last = grouped.last, last.day == day {
                grouped[grouped.count - 1] = MeetingDay(day: day, meetings: last.meetings + [meeting])
            } else {
                grouped.append(MeetingDay(day: day, meetings: [meeting]))
            }
        }
        days = grouped
    }

    func delete(_ meeting: StoredMeeting) throws {
        try fileSystem.removeItem(at: meeting.folder)
        MeetingDeleted(folder: meeting.folder).post(on: notificationCenter)
        reload()
    }
}
