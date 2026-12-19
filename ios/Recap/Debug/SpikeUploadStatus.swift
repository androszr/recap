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
}
#endif
