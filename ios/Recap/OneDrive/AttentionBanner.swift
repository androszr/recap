import Foundation

enum BannerAction: Equatable {
    case chooseFolder, tryAgain, sendToOneDrive, ok

    var title: String {
        switch self {
        case .chooseFolder: "Choose folder"
        case .tryAgain: "Try again"
        case .sendToOneDrive: "Send to OneDrive"
        case .ok: "OK"
        }
    }
}

/// Everything `AttentionBanner.current` reads, as plain values.
struct BannerInput: Equatable {
    var folderChosen: Bool
    var meetingsWaiting: Int
    var pausedReason: HandoffCoordinator.PauseReason?
    /// The oldest meeting handed over and not yet reported uploaded.
    var oldestHandedOverNotUploaded: Date?
    var reportsUploadStatus: Bool
    var mainRoute: HandoffPolicy.Route
    var now: Date
    var dismissed: AttentionBanner?
    /// A waiting meeting's last attempt failed for lack of space.
    var outOfSpace = false
    /// The saved bookmark can no longer be reached.
    var folderLost = false

    /// A meeting handed over and still not uploaded after this long raises `waitingForUpload`.
    static let uploadWait: TimeInterval = 3600
}

/// What, if anything, needs the person. At most one at a time, the most important first.
enum AttentionBanner: Equatable {
    case noFolder, folderLost, unavailable, blockedByPolicy, waitingForUpload, quota

    var message: String {
        switch self {
        case .noFolder: "Choose the bob-meetings folder so meetings go to OneDrive"
        case .folderLost:
            "Choose the bob-meetings folder again — the app lost track of it (this can happen after OneDrive updates or signs out)"
        case .unavailable:
            "Can't reach OneDrive right now — open the OneDrive app and check you're signed in with your work account. Meetings wait on this iPhone."
        case .blockedByPolicy:
            "Your company's phone rules don't let this app save into OneDrive. Use Send to OneDrive on each meeting."
        case .waitingForUpload: "Meetings are waiting for the OneDrive app — open it so it can upload them."
        case .quota: "This iPhone or OneDrive is out of space."
        }
    }

    var actions: [BannerAction] {
        switch self {
        case .noFolder, .folderLost: [.chooseFolder]
        case .unavailable: [.tryAgain, .sendToOneDrive]
        case .blockedByPolicy: [.sendToOneDrive]
        case .waitingForUpload, .quota: [.ok]
        }
    }

    var symbolName: String {
        switch self {
        case .noFolder, .folderLost: "folder.badge.questionmark"
        case .unavailable: "icloud.slash"
        case .blockedByPolicy: "lock.shield"
        case .waitingForUpload: "arrow.up.circle"
        case .quota: "externaldrive.badge.exclamationmark"
        }
    }

    /// The banner that applies, ignoring any dismissal.
    static func candidate(_ input: BannerInput) -> AttentionBanner? {
        // The share-sheet route never uses the folder, so no folder banner can apply.
        if input.mainRoute == .folder {
            if !input.folderChosen, input.meetingsWaiting > 0 { return .noFolder }
            if input.folderChosen, input.folderLost, input.meetingsWaiting > 0 { return .folderLost }
            switch input.pausedReason {
            case .folderLost: return .folderLost
            case .unavailable: return .unavailable
            case .blockedByPolicy: return .blockedByPolicy
            case .noFolder, nil: break
            }
            if input.reportsUploadStatus, let oldest = input.oldestHandedOverNotUploaded,
               input.now.timeIntervalSince(oldest) > BannerInput.uploadWait { return .waitingForUpload }
            if input.outOfSpace { return .quota }
        }
        return nil
    }

    /// The banner to show: the applicable one, unless the person already dismissed that very kind.
    static func current(_ input: BannerInput) -> AttentionBanner? {
        guard let found = candidate(input), found != input.dismissed else { return nil }
        return found
    }
}
