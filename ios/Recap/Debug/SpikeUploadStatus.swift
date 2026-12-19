#if DEBUG
import Foundation

/// What the file provider says about one file's upload.
nonisolated enum SpikeUploadStatus: Equatable, Sendable {
    case uploaded, uploading, waiting, notReported

    static func from(isUploading: Bool?, isUploaded: Bool?) -> SpikeUploadStatus {
        if isUploaded == true { return .uploaded }
        if isUploading == true { return .uploading }
        if isUploading != nil || isUploaded != nil { return .waiting }
        return .notReported
    }

    /// Several files: uploaded only when every one is, otherwise the first that is not.
    static func combined(_ statuses: [SpikeUploadStatus]) -> SpikeUploadStatus {
        guard !statuses.isEmpty else { return .notReported }
        return statuses.first { $0 != .uploaded } ?? .uploaded
    }
}
#endif
