import SwiftUI
import UIKit

/// What a share sheet is opened with. `Identifiable` so a sheet can be driven by an optional.
struct ShareRequest: Identifiable {
    let id = UUID()
    let urls: [URL]
    let what: MeetingShareItems.What
    let source: Source

    enum Source: String { case detail, banner }

    /// Builds the items off the main thread (zipping a long meeting takes a moment). Nil when the folder is refused
    /// or the zip fails; the person then simply sees no sheet.
    static func make(folder: URL, whole: Bool, source: Source) async -> ShareRequest? {
        let asZip = HandoffPolicy.shareFolderAsZip
        let made = await Task.detached { try? MeetingShareItems.items(for: folder, whole: whole, asZip: asZip) }.value
        guard let made else { return nil }
        return ShareRequest(urls: made.urls, what: made.what, source: source)
    }
}

/// The system share sheet. When the person completes a share, `meeting_shared_to_onedrive` is counted and the
/// temporary zip is removed; a dismissed sheet only removes the zip.
struct SystemShareSheet: UIViewControllerRepresentable {
    let request: ShareRequest
    var onFinish: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: request.urls, applicationActivities: nil)
        let what = request.what
        let source = request.source
        let onFinish = onFinish
        controller.completionWithItemsHandler = { _, completed, _, _ in
            if completed {
                Analytics.track("meeting_shared_to_onedrive", ["what": what.rawValue, "source": source.rawValue])
            }
            MeetingShareItems.purgeTemporary()
            onFinish()
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// The plain system share sheet for one meeting's audio, opened from the VoiceOver "Share" action on a list row
/// (the visual route is the row's swipe `ShareLink`). Nothing is counted on completion: the open is `meeting_shared`.
struct AudioShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// An `Identifiable` wrapper so a sheet can be driven by an optional URL.
struct AudioShareRequest: Identifiable {
    let url: URL
    var id: URL { url }
}
