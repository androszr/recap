import Foundation
import Testing
@testable import Recap

@MainActor
private final class Events {
    var list: [(name: String, properties: [String: any Sendable])] = []
}

@MainActor
struct OneDriveSetupTests {
    private let folder = URL(fileURLWithPath: "/OneDrive/bob-meetings", isDirectory: true)

    private func model(_ store: FakeBookmarkStore, _ events: Events) -> OneDriveFolderModel {
        OneDriveFolderModel(bookmark: FolderBookmark(store: store), expectedName: "bob-meetings",
                            track: { name, props in events.list.append((name, props)) })
    }

    private func store(_ url: URL, stale: Bool = false) -> FakeBookmarkStore {
        let s = FakeBookmarkStore()
        s.directories = [url]
        s.resolution = (url, stale)
        return s
    }

    @Test func oneDrivePageSitsBeforeTheLast() {
        #expect(OnboardingModel.pages(inserting: .oneDrive, beforeLast: OnboardingModel.defaultPages) == [.welcome, .microphone, .oneDrive, .startAnywhere])
    }

    @Test func copyForBothRoutes() {
        #expect(OneDriveSetupCopy.title == "Keep your meetings in OneDrive")
        #expect(OneDriveSetupCopy.steps(.folder).count == 3)
        // The picker opens on Recents; OneDrive only shows under Browse ▸ Locations, and only once switched on there.
        #expect(OneDriveSetupCopy.steps(.folder)[1].contains("Browse") == true)
        #expect(OneDriveSetupCopy.note(.folder)?.contains("Edit ▸ OneDrive on") == true)
        #expect(OneDriveSetupCopy.note(.shareSheet) == nil)
        #expect(OneDriveSetupCopy.primaryButton(.folder, chosen: false) == "Choose folder")
        #expect(OneDriveSetupCopy.primaryButton(.folder, chosen: true) == "Continue")
        #expect(OneDriveSetupCopy.secondaryButton(.folder, chosen: false) == "Later — meetings wait on this iPhone")
        #expect(OneDriveSetupCopy.body(.shareSheet)?.contains("Send to OneDrive") == true)
        #expect(OneDriveSetupCopy.primaryButton(.shareSheet, chosen: false) == "Got it")
        #expect(OneDriveSetupCopy.secondaryButton(.shareSheet, chosen: false) == nil)
    }

    @Test func sectionStateInEveryState() {
        let ok = OneDriveSectionState(state: .ready(url: folder, name: "bob-meetings"), route: .folder, expectedName: "bob-meetings")
        #expect(ok.folderTitle == "bob-meetings")
        #expect(ok.nameWarning == nil)
        #expect(ok.showsChangeFolder)
        let other = OneDriveSectionState(state: .ready(url: folder, name: "Meetings"), route: .folder, expectedName: "bob-meetings")
        #expect(other.nameWarning == "This folder is called 'Meetings', not bob-meetings. Meetings still go there.")
        let none = OneDriveSectionState(state: .notChosen, route: .folder, expectedName: "bob-meetings")
        #expect(none.folderTitle == "No folder chosen")
        let lost = OneDriveSectionState(state: .lost(.unresolvable), route: .folder, expectedName: "bob-meetings")
        #expect(lost.folderTitle == "Folder lost — choose it again")
        #expect(none.routeSentence == "New meetings go into this folder and the OneDrive app uploads them.")
        let share = OneDriveSectionState(state: .notChosen, route: .shareSheet, expectedName: "bob-meetings")
        #expect(!share.showsFolderRow && !share.showsChangeFolder && share.nameWarning == nil)
        #expect(share.routeSentence.contains("Send to OneDrive"))
    }

    @Test func pickFiresChosenWithSourceAndName() {
        let events = Events()
        let m = model(store(folder), events)
        m.pick(folder, source: .onboarding)
        #expect(events.list.map(\.name) == ["onedrive_folder_chosen"])
        #expect(events.list[0].properties["source"] as? String == "onboarding")
        #expect(events.list[0].properties["named_bob_meetings"] as? Bool == true)
        #expect(m.pendingNameQuestion == nil)
        #expect(m.state == .ready(url: folder, name: "bob-meetings"))
    }

    @Test func wrongNameAsksAndCanBeAccepted() {
        let events = Events()
        let other = URL(fileURLWithPath: "/On My iPhone/Meetings", isDirectory: true)
        let m = model(store(other), events)
        m.pick(other, source: .settings)
        #expect(events.list[0].properties["named_bob_meetings"] as? Bool == false)
        #expect(m.pendingNameQuestion == "This folder is called 'Meetings', not bob-meetings. Use it anyway?")
        m.useAnyway()
        #expect(m.pendingNameQuestion == nil)
        #expect(m.state == .ready(url: other, name: "Meetings"))
    }

    @Test func lostFiresOnceAcrossRefreshes() {
        let events = Events()
        let s = store(folder)
        let m = model(s, events)
        m.pick(folder, source: .onboarding)
        s.resolution = nil
        m.refresh()
        m.refresh()
        #expect(events.list.filter { $0.name == "onedrive_folder_lost" }.count == 1)
        #expect(events.list.last?.properties["reason"] as? String == "unresolvable")
        #expect(m.state == .lost(.unresolvable))
    }

    @Test func staleFiresRefreshedOnce() {
        let events = Events()
        let s = store(folder)
        let m = model(s, events)
        m.pick(folder, source: .onboarding)
        s.staleOnce = true
        s.resolution = (folder, true)
        m.refresh()
        m.refresh()
        #expect(events.list.filter { $0.name == "onedrive_folder_refreshed" }.count == 1)
    }

    @Test func noEventCarriesAFolderName() {
        let events = Events()
        let m = model(store(folder), events)
        m.pick(folder, source: .settings)
        for event in events.list {
            for value in event.properties.values { #expect((value as? String)?.contains("bob-meetings") != true) }
        }
    }

    @Test func pickThatReSavesAStaleBookmarkFiresRefreshed() {
        let events = Events()
        let s = store(folder)
        let m = model(s, events)
        s.resolution = (folder, true)
        m.pick(folder, source: .settings)
        #expect(events.list.filter { $0.name == "onedrive_folder_refreshed" }.count == 1)
    }

    @Test func inertFallbackIsStable() {
        #expect(OneDriveFolderModel.inert() === OneDriveFolderModel.inert())
    }

    @Test func failedSaveShowsOneLineUntilNextSuccessOrCancel() {
        let events = Events()
        let s = store(folder)
        let m = model(s, events)
        s.failMake = true
        m.pick(folder, source: .settings)
        #expect(m.lastPickFailed)
        #expect(OneDriveSectionState.pickFailure(m.lastPickFailed) == "Couldn't use that folder — try again")
        #expect(events.list.isEmpty)
        m.clearPickFailure()
        #expect(OneDriveSectionState.pickFailure(m.lastPickFailed) == nil)
        s.failMake = true
        m.pick(folder, source: .settings)
        s.failMake = false
        m.pick(folder, source: .settings)
        #expect(!m.lastPickFailed)
    }

    @Test func inertModelPersistsNothing() {
        let m = OneDriveFolderModel.inert()
        m.pick(folder, source: .onboarding)
        #expect(m.lastPickFailed)
        #expect(m.state == .notChosen)
    }
}
