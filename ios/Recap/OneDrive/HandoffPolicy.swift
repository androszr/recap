import Foundation

/// The two constants the device spike (`docs/device-spike.md`) decides. Nothing else reads the spike's rows.
enum HandoffPolicy {
    enum Route { case folder, shareSheet }

    /// `.folder` while the spike rows "Picker shows OneDrive…", "Picker reaches OneDrive ▸ bob-meetings" and
    /// "50 MB write…" pass; `.shareSheet` when the company's phone rules hide OneDrive from the picker.
    static let mainRoute: Route = .folder

    /// The spike row "Provider reports upload status": whether the OneDrive app tells us a file went up.
    static let reportsUploadStatus = false
}
