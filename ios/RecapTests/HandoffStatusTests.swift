import Foundation
import Testing
@testable import Recap

@MainActor
struct HandoffStatusTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry(copied: Bool = false, error: HandoffError? = nil, uploadedAt: Date? = nil) -> QueueEntry {
        let state: QueueFileState = copied ? .copied : .queued
        return QueueEntry(
            folder: "2026-12-19T09-05-03Z_abcdef12", revision: 1,
            files: [
                QueueFile(name: "audio.m4a", size: 10, sha256: "a", state: state),
                QueueFile(name: "DONE.json", size: 2, sha256: "b", state: state),
            ],
            nextAttemptAt: now, lastError: error, uploadedAt: uploadedAt)
    }

    private func chip(
        _ entry: QueueEntry?, paused: HandoffCoordinator.PauseReason? = nil, target: TargetStatus? = nil,
        reports: Bool = false, route: HandoffPolicy.Route = .folder
    ) -> HandoffStatus {
        HandoffStatus.make(entry: entry, pausedReason: paused, targetStatus: target, reportsUploadStatus: reports, mainRoute: route)
    }

    @Test func noEntryAndQueuedMeansSavedOnPhone() {
        #expect(chip(nil) == .savedOnPhone)
        #expect(chip(entry()) == .savedOnPhone)
    }

    @Test func allFilesCopiedMeansHandedToOneDrive() {
        #expect(chip(entry(copied: true)) == .handedToOneDrive)
    }

    @Test func uploadedOnlyWhereThePhoneCanTell() {
        #expect(chip(entry(copied: true), target: .uploaded, reports: true) == .uploaded)
        #expect(chip(entry(copied: true), target: .uploaded, reports: false) == .handedToOneDrive)
        #expect(chip(entry(copied: true), target: .uploading, reports: true) == .handedToOneDrive)
    }

    @Test func aLastErrorIsAFailure() {
        for error in [HandoffError.folderLost, .unavailable, .blockedByPolicy, .quota, .transient] {
            #expect(chip(entry(error: error)) == .failed(error))
        }
        #expect(chip(entry(error: .transient)).isFailed)
        #expect(chip(entry(error: .transient)).title == "Failed — tap to retry")
    }

    @Test func aPauseThatAffectsTheEntryIsAFailureAndNoFolderIsNot() {
        #expect(chip(entry(), paused: .unavailable) == .failed(.unavailable))
        #expect(chip(entry(), paused: .noFolder) == .savedOnPhone)
        #expect(chip(entry(error: .noFolder)) == .savedOnPhone)
        // A finished meeting is not touched by a pause on later ones.
        #expect(chip(entry(copied: true), paused: .folderLost) == .handedToOneDrive)
    }

    @Test func theShareSheetRouteIsAlwaysSavedOnPhone() {
        #expect(chip(entry(copied: true), route: .shareSheet) == .savedOnPhone)
        #expect(chip(entry(error: .blockedByPolicy), paused: .blockedByPolicy, route: .shareSheet) == .savedOnPhone)
    }

    @Test func everyStateHasATitleAndASymbol() {
        let states: [HandoffStatus] = [.savedOnPhone, .handedToOneDrive, .uploaded, .failed(.quota)]
        #expect(Set(states.map(\.title)).count == 4)
        #expect(states.allSatisfy { !$0.symbolName.isEmpty })
    }

    // MARK: AttentionBanner

    private func input(
        chosen: Bool = true, waiting: Int = 1, paused: HandoffCoordinator.PauseReason? = nil, oldest: Date? = nil,
        reports: Bool = false, route: HandoffPolicy.Route = .folder, dismissed: AttentionBanner? = nil, space: Bool = false
    ) -> BannerInput {
        BannerInput(
            folderChosen: chosen, meetingsWaiting: waiting, pausedReason: paused, oldestHandedOverNotUploaded: oldest,
            reportsUploadStatus: reports, mainRoute: route, now: now, dismissed: dismissed, outOfSpace: space)
    }

    @Test func noFolderWithMeetingsWaitingAsksToChoose() {
        let banner = AttentionBanner.current(input(chosen: false))
        #expect(banner == .noFolder)
        #expect(banner?.actions == [.chooseFolder])
    }

    @Test func noFolderAndNothingWaitingShowsNothing() {
        #expect(AttentionBanner.current(input(chosen: false, waiting: 0)) == nil)
        #expect(AttentionBanner.current(input()) == nil)
    }

    @Test func eachPausedReasonHasItsBannerAndActions() {
        #expect(AttentionBanner.current(input(paused: .folderLost)) == .folderLost)
        #expect(AttentionBanner.folderLost.actions == [.chooseFolder])
        #expect(AttentionBanner.current(input(paused: .unavailable)) == .unavailable)
        #expect(AttentionBanner.unavailable.actions == [.tryAgain, .sendToOneDrive])
        #expect(AttentionBanner.current(input(paused: .blockedByPolicy)) == .blockedByPolicy)
        #expect(AttentionBanner.blockedByPolicy.actions == [.sendToOneDrive])
    }

    @Test func waitingForUploadOnlyAfterAnHourAndOnlyWithReporting() {
        let old = now.addingTimeInterval(-3601)
        let fresh = now.addingTimeInterval(-3599)
        #expect(AttentionBanner.current(input(oldest: old, reports: true)) == .waitingForUpload)
        #expect(AttentionBanner.current(input(oldest: fresh, reports: true)) == nil)
        #expect(AttentionBanner.current(input(oldest: old, reports: false)) == nil)
        #expect(AttentionBanner.waitingForUpload.actions == [.ok])
    }

    @Test func aLostFolderBeatsNoFolder() {
        var lost = input(chosen: true)
        lost.folderLost = true
        #expect(AttentionBanner.current(lost) == .folderLost)
        lost.meetingsWaiting = 0
        #expect(AttentionBanner.current(lost) == nil)
    }

    @Test func quotaOffersOK() {
        #expect(AttentionBanner.current(input(space: true)) == .quota)
        #expect(AttentionBanner.quota.actions == [.ok])
    }

    @Test func theHigherPriorityBannerWins() {
        #expect(AttentionBanner.current(input(chosen: false, paused: .unavailable, space: true)) == .noFolder)
        #expect(AttentionBanner.current(input(paused: .unavailable, space: true)) == .unavailable)
        let old = now.addingTimeInterval(-7200)
        #expect(AttentionBanner.current(input(oldest: old, reports: true, space: true)) == .waitingForUpload)
    }

    @Test func theShareSheetRouteShowsNoFolderBanner() {
        #expect(AttentionBanner.current(input(chosen: false, paused: .folderLost, route: .shareSheet)) == nil)
    }

    @Test func aDismissedKindStaysHiddenUntilTheKindChanges() {
        #expect(AttentionBanner.current(input(paused: .unavailable, dismissed: .unavailable)) == nil)
        #expect(AttentionBanner.current(input(paused: .folderLost, dismissed: .unavailable)) == .folderLost)
    }

    @Test func everyBannerHasWordsAndASymbol() {
        let all: [AttentionBanner] = [.noFolder, .folderLost, .unavailable, .blockedByPolicy, .waitingForUpload, .quota]
        #expect(all.allSatisfy { !$0.message.isEmpty && !$0.symbolName.isEmpty && !$0.actions.isEmpty })
        #expect(AttentionBanner.quota.message == "This iPhone or OneDrive is out of space.")
    }

    // MARK: Onboarding content and delete wording

    @Test func onboardingContentFollowsTheRoute() {
        let folder = OneDriveOnboardingContent.make(route: .folder)
        #expect(folder.primaryButton == "Choose folder")
        #expect(folder.secondaryButton == "Later — meetings wait on this iPhone")
        #expect(folder.bodyLines.count == 3)
        let share = OneDriveOnboardingContent.make(route: .shareSheet)
        #expect(share.primaryButton == "Got it")
        #expect(share.secondaryButton == nil)
        #expect(share.bodyLines.joined().contains("Send to OneDrive button: tap it, choose OneDrive, choose bob-meetings, tap Upload"))
    }

    @Test func deleteConfirmationIsTheExactSentence() {
        #expect(MeetingListModel.deleteConfirmation == "Removes it from this iPhone; the copy in OneDrive stays")
    }
}

@MainActor
struct FolderChosenEventTests {
    @Test func recordingStartedCarriesFolderChosen() {
        let on = RecordingEvents.started(source: .appButton, languageHint: .pl, locked: false, folderChosen: true)
        #expect(on["folder_chosen"] as? Bool == true)
        let off = RecordingEvents.started(source: .appButton, languageHint: .pl, locked: false)
        #expect(off["folder_chosen"] as? Bool == false)
    }

    @Test func onboardingCompletedCarriesFolderChosen() {
        var sent: [(String, Bool)] = []
        let defaults = UserDefaults(suiteName: "folder-chosen-\(UUID().uuidString)")!
        let model = OnboardingModel(
            defaults: defaults,
            track: { name, properties in sent.append((name, properties["folder_chosen"] as? Bool ?? false)) },
            folderChosen: { true })
        model.complete()
        #expect(sent.contains { $0.0 == "onboarding_completed" && $0.1 })
    }
}
