import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The system folder picker, presented with `.sheet`. The URL it returns carries its security scope.
struct FolderPicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void
    var onCancel: () -> Void = {}

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: FolderPicker
        init(parent: FolderPicker) { self.parent = parent }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onPick(url) } else { parent.onCancel() }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.onCancel()
        }
    }
}

/// The picker sheet plus the wrong-name question, shared by the setup page and Settings.
struct OneDriveFolderChooser: ViewModifier {
    var folder: OneDriveFolderModel
    var source: OneDriveFolderModel.ChoiceSource
    @Binding var showPicker: Bool
    /// Handled once the sheet has gone, so the name question never opens over a dismissing sheet.
    @State private var pickedURL: URL?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showPicker, onDismiss: {
                guard let url = pickedURL else { folder.clearPickFailure(); return }
                pickedURL = nil
                folder.pick(url, source: source)
            }) {
                FolderPicker(onPick: { url in
                    pickedURL = url
                    showPicker = false
                }, onCancel: { showPicker = false })
                .ignoresSafeArea()
            }
            .confirmationDialog(
                folder.pendingNameQuestion ?? "",
                isPresented: Binding(
                    get: { folder.pendingNameQuestion != nil },
                    set: { shown in if !shown { folder.useAnyway() } }),
                titleVisibility: .visible
            ) {
                Button("Use it") { folder.useAnyway() }
                Button("Choose again") {
                    folder.chooseAgain()
                    // The dialog is gone before the picker opens: never two presentations at once.
                    Task { @MainActor in showPicker = true }
                }
            }
    }
}

extension View {
    func oneDriveFolderChooser(folder: OneDriveFolderModel, source: OneDriveFolderModel.ChoiceSource, showPicker: Binding<Bool>) -> some View {
        modifier(OneDriveFolderChooser(folder: folder, source: source, showPicker: showPicker))
    }
}
