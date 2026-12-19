import Foundation
import Testing
@testable import Recap

struct MeetingShareItemsTests {
    private struct Rig {
        let base: URL
        let library: URL
        let temp: URL
        let folder: URL

        init() throws {
            base = FileManager.default.temporaryDirectory.appending(path: "share-items-\(UUID().uuidString)", directoryHint: .isDirectory)
            library = base.appending(path: "Meetings", directoryHint: .isDirectory)
            temp = base.appending(path: "tmp", directoryHint: .isDirectory)
            folder = library.appending(path: "2026-12-19T09-05-03Z_abcdef12", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            for name in [MeetingFolder.audioFile, MeetingFolder.metaFile, MeetingFolder.doneFile] {
                try Data(String(repeating: name, count: 50).utf8).write(to: folder.appending(path: name))
            }
        }

        func remove() { try? FileManager.default.removeItem(at: base) }
    }

    @Test func wholeAsFolderIsTheFolderItself() throws {
        let rig = try Rig()
        defer { rig.remove() }
        let result = try MeetingShareItems.items(for: rig.folder, whole: true, asZip: false, libraryRoot: rig.library, temporaryRoot: rig.temp)
        #expect(result.what == .folder)
        #expect(result.urls.count == 1)
        #expect(result.urls[0].lastPathComponent == rig.folder.lastPathComponent)
    }

    @Test func wholeAsZipIsOneReadableNonEmptyZip() throws {
        let rig = try Rig()
        defer { rig.remove() }
        let result = try MeetingShareItems.items(for: rig.folder, whole: true, asZip: true, libraryRoot: rig.library, temporaryRoot: rig.temp)
        #expect(result.what == .zip)
        #expect(result.urls.count == 1)
        let zip = result.urls[0]
        #expect(zip.lastPathComponent == rig.folder.lastPathComponent + ".zip")
        #expect(zip.deletingLastPathComponent().lastPathComponent == "share")
        let data = try Data(contentsOf: zip)
        #expect(!data.isEmpty)
        // A zip starts with the local file header signature.
        #expect(Array(data.prefix(2)) == [0x50, 0x4B])
    }

    @Test func audioIsJustTheAudioFile() throws {
        let rig = try Rig()
        defer { rig.remove() }
        let result = try MeetingShareItems.items(for: rig.folder, whole: false, asZip: true, libraryRoot: rig.library, temporaryRoot: rig.temp)
        #expect(result.what == .audio)
        #expect(result.urls.map(\.lastPathComponent) == ["audio.m4a"])
    }

    @Test func aFolderOutsideTheLibraryIsRefused() throws {
        let rig = try Rig()
        defer { rig.remove() }
        let outside = rig.base.appending(path: "Elsewhere", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        for whole in [true, false] {
            #expect(throws: MeetingShareItems.ShareError.outsideLibrary) {
                try MeetingShareItems.items(for: outside, whole: whole, asZip: false, libraryRoot: rig.library, temporaryRoot: rig.temp)
            }
        }
        // The library itself and a path that climbs out of it are not meeting folders either.
        #expect(throws: MeetingShareItems.ShareError.outsideLibrary) {
            try MeetingShareItems.items(for: rig.library, whole: true, asZip: false, libraryRoot: rig.library, temporaryRoot: rig.temp)
        }
        let climbing = rig.folder.appending(path: "../../Elsewhere")
        #expect(throws: MeetingShareItems.ShareError.outsideLibrary) {
            try MeetingShareItems.items(for: climbing, whole: true, asZip: false, libraryRoot: rig.library, temporaryRoot: rig.temp)
        }
    }

    @Test func purgeEmptiesTheShareDirectory() throws {
        let rig = try Rig()
        defer { rig.remove() }
        _ = try MeetingShareItems.items(for: rig.folder, whole: true, asZip: true, libraryRoot: rig.library, temporaryRoot: rig.temp)
        let directory = MeetingShareItems.shareDirectory(temporaryRoot: rig.temp)
        #expect(try !FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        MeetingShareItems.purgeTemporary(temporaryRoot: rig.temp)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}
