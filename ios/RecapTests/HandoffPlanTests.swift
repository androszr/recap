import Foundation
import Testing
@testable import Recap

struct HandoffPlanTests {
    private func manifest(revision: Int, audio: String = "a1", meta: String = "m1") -> DoneManifest {
        DoneManifest(revision: revision, writtenAt: Date(timeIntervalSince1970: 0), files: [
            .init(name: "meta.json", size: 10, sha256: meta),
            .init(name: "audio.m4a", size: 100, sha256: audio),
        ])
    }

    @Test func revisionOneOrdersAudioMetaThenDone() {
        #expect(HandoffPlan.files(for: 1, manifest: manifest(revision: 1), previous: nil) == ["audio.m4a", "meta.json", "DONE.json"])
    }

    @Test func laterRevisionCopiesOnlyWhatChanged() {
        let files = HandoffPlan.files(for: 2, manifest: manifest(revision: 2, meta: "m2"), previous: manifest(revision: 1))
        #expect(files == ["meta.json", "DONE.json"])
    }

    @Test func nextFileWithholdsDoneWhileASiblingIsQueued() {
        var entry = QueueEntry(folder: "f", revision: 1, files: [
            QueueFile(name: "audio.m4a", size: 1, sha256: "a"),
            QueueFile(name: "meta.json", size: 1, sha256: "m", state: .copied),
            QueueFile(name: "DONE.json", size: 1, sha256: "d"),
        ], nextAttemptAt: Date())
        #expect(HandoffPlan.nextFile(entry)?.name == "audio.m4a")
        entry.files[0].state = .copied
        #expect(HandoffPlan.nextFile(entry)?.name == "DONE.json")
        entry.files[2].state = .copied
        #expect(HandoffPlan.nextFile(entry) == nil)
    }

    @Test func retryDelayDoublesAndCaps() {
        #expect([1, 2, 3].map(RetryPolicy.delay(attempt:)) == [30, 60, 120])
        #expect(RetryPolicy.delay(attempt: 7) == 1800)
        #expect(RetryPolicy.delay(attempt: 40) == 1800)
    }
}
