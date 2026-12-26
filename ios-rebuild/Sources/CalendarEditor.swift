import SwiftUI
import EventKit
import EventKitUI

/// Use Apple's editor so changes to recurring events and destructive actions
/// follow the user's calendar account permissions and recurrence choices.
struct CalendarEditor: UIViewControllerRepresentable {
    struct Selection: Identifiable {
        let id = UUID()
        let event: EKEvent
    }

    let selection: Selection
    let store: EKEventStore
    let finish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let editor = EKEventEditViewController()
        editor.eventStore = store
        editor.event = selection.event
        editor.editViewDelegate = context.coordinator
        return editor
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let finish: () -> Void
        init(_ finish: @escaping () -> Void) { self.finish = finish }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            finish()
        }
    }
}
