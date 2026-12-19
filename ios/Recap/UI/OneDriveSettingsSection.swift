import SwiftUI

/// Settings' OneDrive section, bound to the folder model. Layout only; values are `OneDriveSectionState`.
struct OneDriveSettingsSection: View {
    var folder: OneDriveFolderModel
    var route: HandoffPolicy.Route = HandoffPolicy.mainRoute
    @State private var showPicker = false

    var body: some View {
        OneDriveSettingsRows(
            content: OneDriveSectionState(state: folder.state, route: route, expectedName: folder.expectedName),
            pickFailure: OneDriveSectionState.pickFailure(folder.lastPickFailed),
            onChange: { showPicker = true },
            // Exactly one presenter: on the Change folder row, never on the Section (which would spread it over every row).
            decorateChangeButton: { button in
                AnyView(button
                    .oneDriveFolderChooser(folder: folder, source: .settings, showPicker: $showPicker)
                    .sensoryFeedback(.success, trigger: folder.choiceCount))
            })
    }
}

/// The section's rows for one state, apart from the model so screen checks can render every state.
struct OneDriveSettingsRows: View {
    let content: OneDriveSectionState
    var pickFailure: String?
    var onChange: () -> Void = {}
    var decorateChangeButton: (AnyView) -> AnyView = { $0 }

    var body: some View {
        Section {
            if content.showsFolderRow {
                Label {
                    Text(content.folderTitle)
                } icon: {
                    Image(systemName: content.isLost ? "exclamationmark.triangle.fill" : "folder")
                        .foregroundStyle(content.isLost ? Color.orange : RecapColor.accent)
                }
                .accessibilityElement(children: .combine)
            }
            if let warning = content.nameWarning {
                Label {
                    Text(warning).font(.recapBody)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange)
                }
                .accessibilityElement(children: .combine)
            }
            if let pickFailure {
                Label {
                    Text(pickFailure).font(.recapBody)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange)
                }
                .accessibilityElement(children: .combine)
            }
            if content.showsChangeFolder {
                decorateChangeButton(AnyView(
                    Button("Change folder", action: onChange)
                        .accessibilityLabel("Change folder")))
            }
        } header: {
            Text("OneDrive")
        } footer: {
            Text(content.routeSentence)
        }
    }
}
