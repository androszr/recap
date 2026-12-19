#if DEBUG
import Testing
@testable import Recap

struct SpikeUploadStatusTests {
    @Test func uploadedWins() {
        #expect(SpikeUploadStatus.from(isUploading: false, isUploaded: true) == .uploaded)
        #expect(SpikeUploadStatus.from(isUploading: true, isUploaded: true) == .uploaded)
    }

    @Test func uploadingWhenOnlyUploading() {
        #expect(SpikeUploadStatus.from(isUploading: true, isUploaded: false) == .uploading)
        #expect(SpikeUploadStatus.from(isUploading: true, isUploaded: nil) == .uploading)
    }

    @Test func waitingWhenAKeyIsReportedButNothingHasHappened() {
        #expect(SpikeUploadStatus.from(isUploading: false, isUploaded: false) == .waiting)
        #expect(SpikeUploadStatus.from(isUploading: nil, isUploaded: false) == .waiting)
    }

    @Test func notReportedWhenBothAreMissing() {
        #expect(SpikeUploadStatus.from(isUploading: nil, isUploaded: nil) == .notReported)
    }

    @Test func combinedIsUploadedOnlyWhenEveryFileIs() {
        #expect(SpikeUploadStatus.combined([.uploaded, .uploaded]) == .uploaded)
        #expect(SpikeUploadStatus.combined([.uploading, .uploaded]) == .uploading)
        #expect(SpikeUploadStatus.combined([.uploaded, .waiting]) == .waiting)
        #expect(SpikeUploadStatus.combined([]) == .notReported)
    }
}
#endif
