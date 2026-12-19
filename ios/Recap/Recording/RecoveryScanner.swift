import AVFoundation
import Foundation
import OSLog

nonisolated struct RecoveredMeeting: Equatable, Sendable {
    let id: UUID
    let folder: URL
    let durationS: TimeInterval
}

/// At launch: turns every `InProgress/<id>/` left behind by a kill or a crash into a normal meeting marked
/// recovered, with a `crash` gap where the recording stopped. Never throws; what it cannot save stays for the next launch.
nonisolated struct RecoveryScanner: Sendable {
    let root: URL
    let writer: MeetingFolderWriter
    let track: @Sendable (String, [String: any Sendable]) -> Void

    private static let log = Logger(subsystem: "recap", category: "recovery")

    init(
        root: URL,
        writer: MeetingFolderWriter,
        track: @escaping @Sendable (String, [String: any Sendable]) -> Void = { _, _ in }
    ) {
        self.root = root
        self.writer = writer
        self.track = track
    }

    /// `@concurrent`: the stitch and the file reads must not run on the main actor the app starts on.
    @concurrent
    func scan(excluding: Set<UUID>) async -> [RecoveredMeeting] {
        let fileManager = FileManager.default
        let folders = ((try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var recovered: [RecoveredMeeting] = []
        for folder in folders {
            if let named = UUID(uuidString: folder.lastPathComponent), excluding.contains(named) { continue }
            if let meeting = await rescue(folder, excluding: excluding) { recovered.append(meeting) }
        }
        return recovered
    }

    private func rescue(_ folder: URL, excluding: Set<UUID>) async -> RecoveredMeeting? {
        let fileManager = FileManager.default
        let files = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let chunks = files
            .filter { $0.lastPathComponent.hasPrefix("chunk-") && $0.pathExtension == "m4a" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        let firstChunkDate = chunks.first.flatMap { Self.date(.creationDate, of: $0) }
        let folderDate = firstChunkDate ?? Self.date(.creationDate, of: folder) ?? Date()
        let session = Self.readSession(in: folder, folderDate: folderDate)
        let id = session.flatMap { UUID(uuidString: $0.id) } ?? UUID(uuidString: folder.lastPathComponent) ?? UUID()
        if excluding.contains(id) { return nil }
        let startedAt = session?.startedAt ?? folderDate

        // Already saved by a run that died before it cleaned up: only the leftovers go.
        let meetingFolder = writer.root.appending(path: MeetingFolder.name(startedAt: startedAt, id: id), directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: meetingFolder.appending(path: MeetingFolder.doneFile).path) {
            try? fileManager.removeItem(at: folder)
            return nil
        }

        var readable: [URL] = []
        for chunk in chunks {
            if Self.opens(chunk) {
                readable.append(chunk)
            } else {
                Self.log.error("skipping an unreadable chunk: \(chunk.lastPathComponent, privacy: .public)")
            }
        }
        guard let lastReadable = readable.last else {
            try? fileManager.removeItem(at: folder)
            return nil
        }

        // Only the recording's own files say when it stopped; a leftover `stitched/` from a failed rescue must not stretch the gap.
        let newest = files
            .filter { $0.lastPathComponent == "session.json" || ($0.lastPathComponent.hasPrefix("chunk-") && $0.pathExtension == "m4a") }
            .compactMap { Self.date(.modificationDate, of: $0) }.max()
        let lastEnd = Self.date(.modificationDate, of: lastReadable) ?? startedAt
        let stitched = folder.appending(path: "stitched", directoryHint: .isDirectory).appending(path: MeetingFolder.audioFile)
        do {
            let seconds = try await AudioStitcher.stitch(chunks: readable, to: stitched)
            let duration = seconds.rounded(.down)
            let crashStart = max(0, lastEnd.timeIntervalSince(startedAt))
            let crashEnd = max(crashStart, (newest ?? lastEnd).timeIntervalSince(startedAt))
            let meta = MeetingMeta(
                id: id,
                startedAt: startedAt,
                endedAt: max(lastEnd, startedAt),
                durationS: duration,
                gaps: (session?.gaps ?? []) + [MeetingGap(startS: crashStart, endS: crashEnd, reason: .crash)],
                recovered: true,
                languageHint: session?.languageHint ?? .pl,
                audio: AudioFormat.current.audioInfo
            )
            let written = try writer.write(audio: stitched, meta: meta)
            try? fileManager.removeItem(at: folder)
            track("recording_recovered", ["duration_s": Int(duration)])
            return RecoveredMeeting(id: id, folder: written, durationS: duration)
        } catch {
            Self.log.error("could not rescue a recording; it stays for the next launch")
            return nil
        }
    }

    private static func readSession(in folder: URL, folderDate: Date) -> SessionFile? {
        guard let data = try? Data(contentsOf: folder.appending(path: "session.json")) else { return nil }
        let decoder = JSONDecoder()
        decoder.userInfo[SessionFile.folderDateKey] = folderDate
        return try? decoder.decode(SessionFile.self, from: data)
    }

    private static func opens(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url) else { return false }
        return file.length > 0
    }

    private static func date(_ key: FileAttributeKey, of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false)))?[key] as? Date
    }
}
