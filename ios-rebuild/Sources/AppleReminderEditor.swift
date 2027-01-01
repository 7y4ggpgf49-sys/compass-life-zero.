import SwiftUI
import EventKit

struct AppleReminderEdit:Identifiable {
    let id = UUID()
    let store:EKEventStore
    let itemID:String?
    let modified:Date?
    let lists:[EKCalendar]
    let listID:String
    let title,notes:String
    let priority:Int
    let due:Date
    let timed:Bool
    let dueFields:DateComponents?
    let hasAlarm:Bool

    @MainActor init(store:EKEventStore,itemID:String?,title:String,due:Date) throws {
        let lists = store.calendars(for:.reminder).filter { $0.allowsContentModifications }
        guard !lists.isEmpty else { throw TaskProgress.Problem("No writable Apple Reminders list available.") }
        self.store = store
        self.itemID = itemID
        self.lists = lists
        if let itemID {
            guard let item = store.calendarItem(withIdentifier:itemID) as? EKReminder,!item.isCompleted,
                  let list = item.calendar,list.allowsContentModifications,let fields = item.dueDateComponents,
                  let date = (fields.calendar ?? Calendar.current).date(from:fields) else {
                throw TaskProgress.Problem("Reminder or list changed. Load the list again.")
            }
            guard !item.hasRecurrenceRules else { throw TaskProgress.Problem("Edit recurring series in Apple Reminders to preserve future occurrences.") }
            listID = list.calendarIdentifier
            modified = item.lastModifiedDate
            self.title = item.title ?? ""
            notes = item.notes ?? ""
            priority = item.priority
            self.due = date
            timed = fields.hour != nil
            dueFields = fields
            hasAlarm = item.hasAlarms
        } else {
            listID = store.defaultCalendarForNewReminders()?.calendarIdentifier ?? lists[0].calendarIdentifier
            modified = nil
            self.title = title
            self.due = due
            timed = true
            dueFields = nil
            notes = ""
            priority = 0
            hasAlarm = true
        }
    }
}

struct AppleReminderEditor:View {
    let edit:AppleReminderEdit
    let finish:() -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title:String
    @State private var notes:String
    @State private var priority:Int
    @State private var due:Date
    @State private var timed:Bool
    @State private var listID:String
    @State private var repeatIndex = 0
    @State private var alarm = true
    @State private var deleting = false
    @State private var confirming = false
    @State private var message = ""
    @State private var submitted = false

    init(edit:AppleReminderEdit,finish:@escaping () -> Void) {
        self.edit = edit
        self.finish = finish
        _title = State(initialValue:edit.title)
        _notes = State(initialValue:edit.notes)
        _priority = State(initialValue:edit.priority)
        _due = State(initialValue:edit.due)
        _timed = State(initialValue:edit.timed)
        _listID = State(initialValue:edit.listID)
    }
    var body:some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Title",text:$title,axis:.vertical)
                    TextField("Notes",text:$notes,axis:.vertical)
                    Picker("List",selection:$listID) {
                        ForEach(edit.lists,id:\.calendarIdentifier) { list in
                            Text(list.title+" • "+(list.source?.title ?? "Local")).tag(list.calendarIdentifier)
                        }
                    }
                    Picker("Priority",selection:$priority) {
                        Text("None").tag(0)
                        Text("High").tag(1)
                        Text("Medium").tag(5)
                        Text("Low").tag(9)
                        if ![0,1,5,9].contains(edit.priority) { Text("Keep original").tag(edit.priority) }
                    }
                    Toggle("Include time",isOn:$timed)
                    DatePicker("Due",selection:$due,displayedComponents:timed ? [.date,.hourAndMinute] : .date)
                    if edit.itemID == nil {
                        Picker("Repeat",selection:$repeatIndex) {
                            Text("Once").tag(0)
                            Text("Daily").tag(1)
                            Text("Weekly").tag(2)
                            Text("Monthly").tag(3)
                            Text("Yearly").tag(4)
                        }
                        if timed { Toggle("Alert at due time",isOn:$alarm) }
                    } else if edit.hasAlarm {
                        Text("Existing alerts keep their settings. Review absolute alert times in Apple Reminders.")
                    }
                }.disabled(submitted)
                Section {
                    Text("Changes may be visible to other people on shared lists. Moving lists can affect linked tasks.").font(.caption)
                    Button("Review save") { deleting = false; confirming = true }
                        .disabled(submitted || title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    if edit.itemID != nil {
                        Button("Delete from Reminders",role:.destructive) { deleting = true; confirming = true }.disabled(submitted)
                    }
                    if !message.isEmpty { Text(message) }
                }
            }
            .navigationTitle("Apple Reminders")
            .scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog(deleting ? "Delete the original Apple reminder?" : "Save to Apple Reminders?",isPresented:$confirming,titleVisibility:.visible) {
                if deleting { Button("Delete permanently",role:.destructive) { commit() } }
                else { Button("Save changes") { commit() } }
            } message:{ Text(deleting ? edit.title : title) }
        }
    }
    private func commit() {
        guard !submitted,EKEventStore.authorizationStatus(for:.reminder) == .fullAccess else {
            message = "Review Reminders access before trying again."
            return
        }
        let store = edit.store
        let item:EKReminder
        if let id = edit.itemID {
            guard let candidate = store.calendarItem(withIdentifier:id) as? EKReminder,
                  candidate.lastModifiedDate == edit.modified,candidate.calendar?.calendarIdentifier == edit.listID,
                  candidate.calendar?.allowsContentModifications == true,!candidate.isCompleted,!candidate.hasRecurrenceRules,
                  candidate.dueDateComponents == edit.dueFields,(candidate.notes ?? "") == edit.notes,
                  (candidate.title ?? "") == edit.title,candidate.priority == edit.priority else {
                message = "Reminder changed since opening. Close and review it again."
                return
            }
            item = candidate
        } else { item = EKReminder(eventStore:store) }
        do {
            if deleting,let id = edit.itemID {
                try store.remove(item,commit:true)
                submitted = true
                guard EKEventStore.authorizationStatus(for:.reminder) == .fullAccess,
                      EKEventStore().calendarItem(withIdentifier:id) == nil else {
                    message = "Delete submitted. Reload the list to verify."
                    return
                }
            } else {
                guard let target = store.calendar(withIdentifier:listID),target.allowsContentModifications,
                      target.allowedEntityTypes.contains(.reminder) else {
                    message = "Choose a writable Reminders list."
                    return
                }
                let cal = Calendar.current
                let fields:Set<Calendar.Component> = timed ? [.calendar,.timeZone,.year,.month,.day,.hour,.minute] : [.calendar,.year,.month,.day]
                let when = cal.dateComponents(fields,from:due)
                if edit.itemID == nil && timed && alarm && (cal.date(from:when) ?? .distantPast) <= .now {
                    message = "Choose a future time for the alert."
                    return
                }
                item.title = title.trimmingCharacters(in:.whitespacesAndNewlines)
                item.calendar = target
                item.priority = priority
                item.notes = notes.isEmpty ? nil : notes
                if edit.itemID == nil || timed != edit.timed || due != edit.due { item.dueDateComponents = when }
                if edit.itemID == nil {
                    if timed && alarm,let date = cal.date(from:when) { item.addAlarm(EKAlarm(absoluteDate:date)) }
                    let rules:[EKRecurrenceFrequency] = [.daily,.weekly,.monthly,.yearly]
                    if (1...rules.count).contains(repeatIndex) {
                        item.startDateComponents = when
                        item.addRecurrenceRule(EKRecurrenceRule(recurrenceWith:rules[repeatIndex-1],interval:1,end:nil))
                    }
                }
                let expected = item.dueDateComponents
                try store.save(item,commit:true)
                submitted = true
                let verifier = EKEventStore()
                guard let observed = verifier.calendarItem(withIdentifier:item.calendarItemIdentifier) as? EKReminder,
                      observed.calendar?.calendarIdentifier == listID,observed.title == title.trimmingCharacters(in:.whitespacesAndNewlines),
                      observed.priority == priority,(observed.notes ?? "") == notes,
                      observed.dueDateComponents == expected,observed.hasRecurrenceRules == (repeatIndex > 0),
                      observed.hasAlarms == (edit.itemID == nil ? timed && alarm : edit.hasAlarm) else {
                    message = "Save submitted. Check the result in Reminders before creating another."
                    return
                }
            }
            finish()
        } catch {
            item.reset()
            message = "Apple could not confirm the change. Check the selected account and list."
        }
    }
}
