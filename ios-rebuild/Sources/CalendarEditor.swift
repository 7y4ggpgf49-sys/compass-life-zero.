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

struct CalendarMove:View {
    let event:EKEvent
    let service:CompassCalendar
    let previous:Date
    let oldEnd:Date
    @State private var start:Date
    @State private var end:Date
    @State private var status = ""
    @State private var saving = false
    @State private var submitted = false
    @State private var approval = false
    @Environment(\.dismiss) private var dismiss

    init(event:EKEvent,service:CompassCalendar,start:Date) {
        self.event = event
        self.service = service
        previous = event.startDate
        oldEnd = event.endDate
        _start = State(initialValue:start)
        _end = State(initialValue:start.addingTimeInterval(event.endDate.timeIntervalSince(event.startDate)))
    }
    var body:some View {
        NavigationStack {
            Form {
                Section(event.title ?? "Event") {
                    Text("Original • "+previous.formatted())
                    DatePicker("Start",selection:$start)
                        .onChange(of:start) { old,new in end = end.addingTimeInterval(new.timeIntervalSince(old)) }
                    DatePicker("End",selection:$end)
                    Text(TimeZone.current.identifier)
                    Text("Applies to this occurrence only. The calendar provider may notify participants.").font(.caption)
                }
                if !status.isEmpty { Text(status) }
                Button("Check conflicts") { check(false) }.disabled(submitted || end <= start || end.timeIntervalSince(start) > 365*86400)
            }
            .disabled(saving)
            .navigationTitle("Move event")
            .toolbar { Button("Cancel") { dismiss() }.disabled(saving) }
            .confirmationDialog("Save this occurrence?",isPresented:$approval,titleVisibility:.visible) {
                Button("Save to Apple Calendar") { check(true) }
            } message:{ Text(start.formatted()+" – "+end.formatted()) }
        }.interactiveDismissDisabled(saving)
    }

    private func check(_ approved:Bool) {
        guard !saving, !submitted, end > start else { return }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            do {
                let events = try await service.events(in:DateInterval(start:start,end:end))
                guard event.refresh(),event.startDate == previous,event.endDate == oldEnd,
                      event.calendar?.allowsContentModifications == true else {
                    status = "Event changed or unavailable. Reload the calendar."
                    return
                }
                let conflicts = events.filter {
                    $0.availability != .free && !($0.calendarItemIdentifier == event.calendarItemIdentifier && $0.startDate == previous)
                }
                guard conflicts.isEmpty else { status = "Conflicts with "+conflicts.map { $0.title ?? "Busy" }.joined(separator:", "); return }
                guard approved else { status = "No overlapping busy events."; approval = true; return }
                event.startDate = start
                event.endDate = end
                do { try service.store.save(event,span:.thisEvent,commit:true) }
                catch { event.rollback(); throw error }
                submitted = true
                let observer = EKEventStore()
                let probe = observer.predicateForEvents(withStart:start,end:end,calendars:nil)
                let matches = observer.events(matching:probe).filter { saved in
                    saved.calendar?.calendarIdentifier == event.calendar?.calendarIdentifier &&
                    saved.calendarItemIdentifier == event.calendarItemIdentifier &&
                    saved.startDate == start && saved.endDate == end && saved.status != .canceled
                }
                guard matches.count == 1 else {
                    status = "Move submitted. Close and refresh the calendar to verify the occurrence before editing again."
                    return
                }
                dismiss()
            } catch { status = error.localizedDescription }
        }
    }
}
