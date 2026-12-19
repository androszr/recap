import Foundation
import Testing
@testable import Recap

struct ChosenFolderPathTests {
    static let folder = "2026-12-19T09-05-03Z_abcdef12"

    @Test func validFolderAndFileIsInsideTheRoot() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try #require(ChosenFolderPath.url(root: root, folder: Self.folder, file: "audio.m4a"))
        let expected = root.resolvingSymlinksInPath().appending(path: Self.folder).appending(path: "audio.m4a")
        #expect(url.path == expected.path)
    }

    @Test func partialNameIsInsideTheRoot() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try #require(ChosenFolderPath.url(root: root, folder: Self.folder, file: ".audio.m4a.partial"))
        #expect(url.lastPathComponent == ".audio.m4a.partial")
    }

    @Test func refusesEverythingElse() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(ChosenFolderPath.url(root: root, folder: "..", file: "audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: "../bob-meetings2", file: "audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: "2026-12-19_abc", file: "audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "notes.txt") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "a/audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "../audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "PROCESSED.json") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: ".PROCESSED.json.partial") == nil)
    }

    @Test func aSymlinkedFolderPointingOutsideIsRefused() throws {
        let base = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appending(path: "bob-meetings", directoryHint: .isDirectory)
        let sibling = base.appending(path: "bob-meetings2", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appending(path: Self.folder), withDestinationURL: sibling)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "audio.m4a") == nil)
    }

    @Test func aFileSymlinkPointingOutsideIsRefused() throws {
        let base = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appending(path: "bob-meetings", directoryHint: .isDirectory)
        let folder = root.appending(path: Self.folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let outside = base.appending(path: "secret.m4a")
        try Data("x".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "audio.m4a"), withDestinationURL: outside)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "audio.m4a") == nil)
        #expect(ChosenFolderPath.url(root: root, folder: Self.folder, file: "meta.json") != nil)
    }
}
