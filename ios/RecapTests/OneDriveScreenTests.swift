import SwiftUI
import Testing
@testable import Recap

@MainActor
struct OneDriveScreenTests {
    private let folder = URL(fileURLWithPath: "/OneDrive/bob-meetings", isDirectory: true)

    private func model(picked: Bool) -> OneDriveFolderModel {
        let store = FakeBookmarkStore()
        store.directories = [folder]
        store.resolution = (folder, false)
        let m = OneDriveFolderModel(bookmark: FolderBookmark(store: store), expectedName: "bob-meetings", track: { _, _ in })
        if picked { m.pick(folder, source: .onboarding) }
        return m
    }

    @Test func setupPageRendersBothRoutesAndAfterAPick() {
        for (name, route, picked) in [("folder", HandoffPolicy.Route.folder, false), ("picked", .folder, true), ("share", .shareSheet, false)] {
            let problems = ScreenCheck.problems(name: "OneDriveSetupPage \(name)", view: OneDriveSetupPage(folder: model(picked: picked), route: route))
            #expect(problems.isEmpty, "\(problems)")
        }
    }

    @Test func settingsSectionRendersEveryState() {
        let states: [(String, FolderBookmark.State)] = [
            ("not chosen", .notChosen),
            ("warning", .ready(url: folder, name: "Meetings")),
            ("lost", .lost(.unresolvable)),
        ]
        for (name, state) in states {
            let content = OneDriveSectionState(state: state, route: .folder, expectedName: "bob-meetings")
            let problems = ScreenCheck.problems(name: "OneDriveSettingsSection \(name)", view: VStack(alignment: .leading) { OneDriveSettingsRows(content: content) })
            #expect(problems.isEmpty, "\(problems)")
        }
        let bound = ScreenCheck.problems(name: "OneDriveSettingsSection bound", view: VStack(alignment: .leading) { OneDriveSettingsSection(folder: model(picked: false)) })
        #expect(bound.isEmpty, "\(bound)")
    }
}
