import Foundation

/// What the first-run OneDrive page says and offers for a route. Pure; the words live in `OneDriveSetupCopy`.
struct OneDriveOnboardingContent: Equatable {
    let title: String
    let bodyLines: [String]
    let primaryButton: String
    let secondaryButton: String?

    static func make(route: HandoffPolicy.Route) -> OneDriveOnboardingContent {
        switch route {
        case .folder:
            OneDriveOnboardingContent(
                title: OneDriveSetupCopy.title,
                bodyLines: OneDriveSetupCopy.steps(route),
                primaryButton: OneDriveSetupCopy.primaryButton(route, chosen: false),
                secondaryButton: OneDriveSetupCopy.secondaryButton(route, chosen: false))
        case .shareSheet:
            // Share-first: the folder is never asked for; the page explains the two taps.
            OneDriveOnboardingContent(
                title: OneDriveSetupCopy.title,
                bodyLines: [OneDriveSetupCopy.body(route) ?? ""],
                primaryButton: OneDriveSetupCopy.primaryButton(route, chosen: false),
                secondaryButton: nil)
        }
    }
}
