import Foundation

/// Posted once a meeting folder is complete on disk; the OneDrive hand-off follows along.
nonisolated struct MeetingRevisionWritten: Sendable, Equatable {
    let folder: URL
    let revision: Int

    func post(on center: NotificationCenter = .default) {
        center.post(name: .meetingRevisionWritten, object: self)
    }

    init(folder: URL, revision: Int) {
        self.folder = folder
        self.revision = revision
    }

    init?(_ notification: Notification) {
        guard notification.name == .meetingRevisionWritten, let value = notification.object as? MeetingRevisionWritten else { return nil }
        self = value
    }
}

extension Notification.Name {
    nonisolated static let meetingRevisionWritten = Notification.Name("recap.meetingRevisionWritten")
}

/// Saves a finished meeting: sound, then description, then the `DONE.json` note last, each whole or not at all.
nonisolated struct MeetingFolderWriter: Sendable {
    enum Error: Swift.Error, Equatable { case newerSchema }

    let root: URL
    let fileSystem: any MeetingFileSystem
    let notificationCenter: NotificationCenter
    let clock: @Sendable () -> Date

    init(
        root: URL,
        fileSystem: any MeetingFileSystem = LiveMeetingFileSystem(),
        notificationCenter: NotificationCenter = .default,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.root = root
        self.fileSystem = fileSystem
        self.notificationCenter = notificationCenter
        self.clock = clock
    }

    @discardableResult
    func write(audio: URL, meta: MeetingMeta, revision: Int = 1) throws -> URL {
        let folder = root.appending(path: MeetingFolder.name(startedAt: meta.startedAt, id: meta.id), directoryHint: .isDirectory)
        try fileSystem.createDirectory(at: folder)

        let metaURL = folder.appending(path: MeetingFolder.metaFile)
        if fileSystem.fileExists(at: metaURL) {
            // Only the schema key is read, so a file without an id is still recognised as newer.
            struct SchemaOnly: Decodable {
                let schema: Int
                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: Key.self)
                    schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? 1
                }
                enum Key: String, CodingKey { case schema }
            }
            let existing = try JSONDecoder().decode(SchemaOnly.self, from: Data(contentsOf: metaURL))
            if existing.schema > 1 { throw Error.newerSchema }
        }

        for stray in try fileSystem.contentsOfDirectory(at: folder) {
            let name = stray.lastPathComponent
            if name.hasPrefix(".") && name.hasSuffix(".tmp") { try fileSystem.removeItem(at: stray) }
        }

        // A rewrite drops the previous revision's DONE.json first, so a crash before the new one lands
        // leaves a folder that reads as incomplete rather than complete with a stale manifest.
        let doneURL = folder.appending(path: MeetingFolder.doneFile)
        if fileSystem.fileExists(at: doneURL) { try fileSystem.removeItem(at: doneURL) }

        let audioURL = folder.appending(path: MeetingFolder.audioFile)
        try fileSystem.copyAtomically(from: audio, to: audioURL)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try fileSystem.writeAtomically(try encoder.encode(meta), to: metaURL)

        let manifest = DoneManifest(
            revision: revision,
            writtenAt: clock(),
            files: [try DoneManifest.entry(for: audioURL), try DoneManifest.entry(for: metaURL)]
        )
        let doneEncoder = JSONEncoder()
        doneEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try fileSystem.writeAtomically(try doneEncoder.encode(manifest), to: doneURL)

        MeetingRevisionWritten(folder: folder, revision: revision).post(on: notificationCenter)
        return folder
    }
}
