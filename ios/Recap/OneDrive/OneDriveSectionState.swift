import Foundation

/// What Settings' OneDrive section shows for a folder state and a route. Pure.
struct OneDriveSectionState: Equatable {
    let state: FolderBookmark.State
    let route: HandoffPolicy.Route
    let expectedName: String

    init(state: FolderBookmark.State, route: HandoffPolicy.Route = HandoffPolicy.mainRoute, expectedName: String) {
        self.state = state
        self.route = route
        self.expectedName = expectedName
    }

    var folderTitle: String {
        switch state {
        case .notChosen: "No folder chosen"
        case .ready(_, let name): name
        case .lost: "Folder lost — choose it again"
        }
    }

    var showsFolderRow: Bool { route == .folder }
    var showsChangeFolder: Bool { route == .folder }

    var nameWarning: String? {
        guard route == .folder, case .ready(_, let name) = state,
              !FolderBookmark.isNamedAsExpected(name, expected: expectedName) else { return nil }
        return "This folder is called '\(name)', not \(expectedName). Meetings still go there."
    }

    var routeSentence: String {
        switch route {
        case .folder: "New meetings go into this folder and the OneDrive app uploads them."
        case .shareSheet: "Your company's phone rules keep this app out of OneDrive — use Send to OneDrive on each meeting."
        }
    }

    var isLost: Bool { if case .lost = state { true } else { false } }

    static let pickFailedLine = "Couldn't use that folder — try again"

    /// The one line shown when saving a picked folder failed.
    static func pickFailure(_ failed: Bool) -> String? { failed ? pickFailedLine : nil }

    static func nameQuestion(folder: String, expected: String) -> String {
        "This folder is called '\(folder)', not \(expected). Use it anyway?"
    }
}
