import Foundation

/// The words on the first-run OneDrive page, by route. Pure, so every state is unit-tested.
enum OneDriveSetupCopy {
    static let title = "Keep your meetings in OneDrive"

    static func steps(_ route: HandoffPolicy.Route) -> [String] {
        switch route {
        case .folder: ["Tap Choose folder", "Browse ▸ Locations ▸ OneDrive ▸ bob-meetings", "Tap Open"]
        case .shareSheet: []
        }
    }

    static func tip(_ route: HandoffPolicy.Route) -> String? {
        route == .folder
            ? "No bob-meetings folder yet? Open the OneDrive app, tap +, Create folder, name it bob-meetings, then come back"
            : nil
    }

    static func note(_ route: HandoffPolicy.Route) -> String? {
        route == .folder
            ? "Sign in to the OneDrive app first. Not under Locations? ⋯ ▸ Edit ▸ OneDrive on"
            : nil
    }

    static func body(_ route: HandoffPolicy.Route) -> String? {
        route == .shareSheet
            ? "Your company's phone rules keep this app out of OneDrive, so each meeting has a Send to OneDrive button: tap it, choose OneDrive, choose bob-meetings, tap Upload"
            : nil
    }

    static func primaryButton(_ route: HandoffPolicy.Route, chosen: Bool) -> String {
        switch route {
        case .folder: chosen ? "Continue" : "Choose folder"
        case .shareSheet: "Got it"
        }
    }

    static func secondaryButton(_ route: HandoffPolicy.Route, chosen: Bool) -> String? {
        route == .folder && !chosen ? "Later — meetings wait on this iPhone" : nil
    }

    static func chosenLine(name: String) -> String { "Chosen: \(name)" }
}
