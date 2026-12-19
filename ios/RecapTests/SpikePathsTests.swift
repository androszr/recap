#if DEBUG
import Foundation
import Testing
@testable import Recap

struct SpikePathsTests {
    private let chosen = URL(filePath: NSTemporaryDirectory()).appending(path: "spikepaths-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test func spikeRootIsUnderscoreSpikeInsideTheChosenFolder() {
        #expect(SpikePaths.spikeRoot(in: chosen) == chosen.appending(path: "_spike", directoryHint: .isDirectory))
    }

    @Test func runFolderNameIsUTCAndShortUUID() {
        let date = Date(timeIntervalSince1970: 1_797_681_600) // 2026-12-19T12:00:00Z
        let id = UUID(uuidString: "1A2B3C4D-0000-0000-0000-000000000000")!
        #expect(SpikePaths.runFolderName(date: date, id: id) == "2026-12-19T12-00-00Z_1a2b3c4d")
    }

    @Test func confinedAcceptsPathsInsideSpike() throws {
        let inside = SpikePaths.spikeRoot(in: chosen).appending(path: "x/y")
        _ = try SpikePaths.confined(inside, to: chosen)
    }

    @Test func confinedRejectsSiblingsAndLookalikes() {
        #expect(throws: SpikeError.outsideSpike) { try SpikePaths.confined(chosen.appending(path: "other"), to: chosen) }
        #expect(throws: SpikeError.outsideSpike) { try SpikePaths.confined(chosen.appending(path: "_spikey"), to: chosen) }
        #expect(throws: SpikeError.outsideSpike) { try SpikePaths.confined(chosen.appending(path: "_spike/../other"), to: chosen) }
    }

    @Test func confinedRejectsASymlinkPointingOut() throws {
        let fm = FileManager.default
        let spike = SpikePaths.spikeRoot(in: chosen)
        let outside = chosen.appending(path: "outside", directoryHint: .isDirectory)
        try fm.createDirectory(at: spike, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: chosen) }
        let link = spike.appending(path: "link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        #expect(throws: SpikeError.outsideSpike) { try SpikePaths.confined(link.appending(path: "file"), to: chosen) }
    }

    @Test func confinedRejectsASpikeFolderThatIsItselfALink() throws {
        let fm = FileManager.default
        let outside = chosen.appending(path: "outside", directoryHint: .isDirectory)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: chosen) }
        try fm.createSymbolicLink(at: SpikePaths.spikeRoot(in: chosen), withDestinationURL: outside)
        #expect(throws: SpikeError.outsideSpike) { try SpikePaths.confined(SpikePaths.spikeRoot(in: chosen).appending(path: "x"), to: chosen) }
    }
}
#endif
