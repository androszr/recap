import Foundation

/// Which files a revision has to copy, and in what order. `DONE.json` is always last.
nonisolated enum HandoffPlan {
    /// Revision 1, or a revision with nothing earlier to compare with: every listed file, sound first.
    /// A later revision: the files whose hash changed against `previous`. Then `DONE.json`.
    static func files(for revision: Int, manifest: DoneManifest, previous: DoneManifest?) -> [String] {
        var names: [String]
        if revision <= 1 || previous == nil {
            names = manifest.files.map(\.name)
        } else {
            let before = Dictionary((previous?.files ?? []).map { ($0.name, $0.sha256) }, uniquingKeysWith: { _, last in last })
            names = manifest.files.filter { before[$0.name] != $0.sha256 }.map(\.name)
        }
        names.removeAll { $0 == MeetingFolder.doneFile }
        let rank: (String) -> Int = { name in
            switch name {
            case MeetingFolder.audioFile: 0
            case MeetingFolder.metaFile: 1
            default: 2
            }
        }
        names = names.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        return names + [MeetingFolder.doneFile]
    }

    /// The next file to copy: the first queued one, `DONE.json` only once every sibling is copied.
    static func nextFile(_ entry: QueueEntry) -> QueueFile? {
        let pending = entry.files.filter { $0.state == .queued }
        if let sibling = pending.first(where: { $0.name != MeetingFolder.doneFile }) { return sibling }
        return pending.first(where: { $0.name == MeetingFolder.doneFile })
    }
}

/// Waits between automatic retries: 30 s, doubling, never more than 30 minutes.
nonisolated enum RetryPolicy {
    static let first: TimeInterval = 30
    static let cap: TimeInterval = 30 * 60

    /// `attempt` is the number of failures so far (1 after the first), so the first wait is 30 s.
    static func delay(attempt: Int) -> TimeInterval {
        let steps = max(attempt - 1, 0)
        guard steps < 12 else { return cap }
        return min(first * TimeInterval(1 << steps), cap)
    }
}
