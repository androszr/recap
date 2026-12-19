import Foundation

/// Where one meeting is on its way to OneDrive, as a person reads it. Pure: plain inputs in, one of four states out.
enum HandoffStatus: Equatable {
    typealias FailureReason = HandoffError

    case savedOnPhone
    case handedToOneDrive
    case uploaded
    case failed(FailureReason)

    /// The state of one meeting's newest queue entry.
    /// - `savedOnPhone`: no entry, nothing copied yet, no folder chosen, or the share-sheet route (nothing is copied).
    /// - `failed`: the entry carries an error, or the whole queue is paused on a reason that affects it.
    /// - `uploaded` only where the phone can tell (`reportsUploadStatus`).
    static func make(
        entry: QueueEntry?,
        pausedReason: HandoffCoordinator.PauseReason?,
        targetStatus: TargetStatus?,
        reportsUploadStatus: Bool,
        mainRoute: HandoffPolicy.Route
    ) -> HandoffStatus {
        guard mainRoute == .folder, let entry else { return .savedOnPhone }
        if entry.isComplete {
            if reportsUploadStatus, targetStatus == .uploaded || entry.uploadedAt != nil { return .uploaded }
            return .handedToOneDrive
        }
        if let error = entry.lastError { return reason(error) }
        if let pausedReason { return reason(pausedReason) }
        return .savedOnPhone
    }

    /// The person fixes a missing folder from the banner; a chip that says "tap to retry" would do nothing.
    private static func reason(_ error: HandoffError) -> HandoffStatus {
        error == .noFolder ? .savedOnPhone : .failed(error)
    }

    private static func reason(_ pause: HandoffCoordinator.PauseReason) -> HandoffStatus {
        switch pause {
        case .noFolder: .savedOnPhone
        case .folderLost: .failed(.folderLost)
        case .unavailable: .failed(.unavailable)
        case .blockedByPolicy: .failed(.blockedByPolicy)
        }
    }

    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }

    var title: String {
        switch self {
        case .savedOnPhone: "Saved on phone"
        case .handedToOneDrive: "Handed to OneDrive"
        case .uploaded: "Uploaded"
        case .failed: "Failed — tap to retry"
        }
    }

    var symbolName: String { chipKind.symbol }

    /// The chip this state draws (step 07's `StatusChip`).
    var chipKind: StatusChip.Kind {
        switch self {
        case .savedOnPhone: .savedOnPhone
        case .handedToOneDrive: .handedToOneDrive
        case .uploaded: .uploaded
        case .failed: .failed
        }
    }
}
