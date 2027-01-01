import SwiftUI
import EventKit
import SwiftData

struct AppleRemindersSection: View {
    @StateObject private var calendar = CompassCalendar()
    @ObservedObject private var links = AppleReminderLinks.shared
    @State private var entries: [CompassCalendar.Reminder] = []
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var message = ""
    @State private var selection: AppleReminderEdit?
    @State private var completedEdit = false
    @State private var request = UUID()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Section("Apple Reminders") {
            NavigationLink("Task completion links") { AppleLinkDesk() }
            TextField("New Apple reminder", text: $title).guideField("New Apple reminder",empty:title.isEmpty)
            DatePicker("Due", selection: $due, in: Date.now...)
            Button("Save in default list with alert") {
                perform {
                    try await calendar.saveReminder(title: title, due: due)
                    title = ""
                    return "Apple accepted the save. Check the list in Reminders."
                }
            }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Choose list, notes, priority and repeat") { open(nil) }
            Button("Load next seven days") { perform { "" } }
            if busy { ProgressView() }
            if !message.isEmpty { Text(message).font(.caption) }
            ForEach(entries) { entry in
                VStack(alignment:.leading,spacing:8) {
                    Text(entry.display)
                    if links.ledger.links.contains(where:{ $0.pair.reminder == entry.id }) {
                        Label("Linked to a Compass task",systemImage:"link").font(.caption)
                    } else {
                        NavigationLink("Link to existing task") { AppleLinkDesk(reminder:entry.id) }
                    }
                    HStack {
                        Button("Review or edit") { open(entry.id) }
                        Spacer()
                        Button("Mark complete") {
                            perform {
                                try await calendar.completeReminder(id:entry.id)
                                let verifier = EKEventStore()
                                guard let item = verifier.calendarItem(withIdentifier:entry.id) as? EKReminder,item.isCompleted else {
                                    return "Completion sent. Check the result in Reminders."
                                }
                                return "Completion verified in Apple Reminders."
                            }
                        }
                    }.buttonStyle(.borderless)
                }
            }
        }.disabled(busy)
            .onAppear { links.load() }
            .onChange(of:phase) { _,value in
                if value == .active && EKEventStore.authorizationStatus(for:.reminder) != .fullAccess {
                    entries = []
                }
            }
            .orbitSheet(item:$selection,onDismiss:{
                if completedEdit {
                    completedEdit = false
                    perform { "Change verified in Apple Reminders." }
                }
            }) { edit in
                AppleReminderEditor(edit:edit) {
                    if edit.itemID == nil { title = "" }
                    completedEdit = true
                    selection = nil
                }
            }
    }

    private func open(_ id:String?) {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let store = calendar.store
                if EKEventStore.authorizationStatus(for:.reminder) == .notDetermined {
                    _ = try await store.requestFullAccessToReminders()
                }
                guard EKEventStore.authorizationStatus(for:.reminder) == .fullAccess else {
                    throw TaskProgress.Problem("Grant Reminders access in iPhone Settings.")
                }
                selection = try AppleReminderEdit(store:store,itemID:id,title:title,due:due)
            } catch { message = error.localizedDescription }
        }
    }

    private func perform(_ change: @escaping @MainActor () async throws -> String) {
        guard !busy, let interval = AgendaPeriod.week.interval() else { return }
        busy = true
        let token = UUID()
        request = token
        Task { @MainActor in
            defer { if request == token { busy = false } }
            entries = []
            message = ""
            do {
                let result = try await change()
                message = result
                // Only a read may time out here. A slow write is never repeated.
                let timeout = Task { @MainActor in
                    do { try await Task.sleep(for:.seconds(25)) } catch { return }
                    if request == token {
                        request = UUID()
                        busy = false
                        message = result + " Refresh timed out. Load the list again."
                    }
                }
                defer { timeout.cancel() }
                let fetched = try await calendar.reminders(in: interval)
                guard request == token,EKEventStore.authorizationStatus(for:.reminder) == .fullAccess else { return }
                entries = fetched
                message = result + " \(entries.count) open reminders due in the next seven days."
            } catch {
                if request == token { message += " " + error.localizedDescription }
            }
        }
    }
}

private struct AppleLinkDesk:View {
    var reminder:String? = nil
    @ObservedObject private var engine = AppleReminderLinks.shared
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @State private var candidate:ReminderLinkPolicy.Endpoint?
    @State private var review = false
    @State private var error = ""
    @State private var filter = ""
    @State private var linked = false
    var body:some View {
        List {
            Section {
                Text("Choose a non-repeating task and reminder. Finishing either one will complete the other when Compass is active. Linking creates no alerts and never copies titles, notes or dates between apps.")
                Text("Reopening, renaming, rescheduling or moving a record may require review. Unlink to keep both versions, then link the open records again if appropriate.")
                if !engine.readable { Button("Reload protected links") { engine.load() } }
                if !engine.message.isEmpty { Text(engine.message) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            if engine.readable {
                if !engine.ledger.links.isEmpty {
                    Section("On this iPhone") {
                        Toggle("Sync linked completions",isOn:Binding(get:{ !engine.ledger.paused },set:{
                            engine.pause(!$0)
                            if $0 { engine.refresh(db.container,manual:true) }
                        }))
                        if !Stability.Service.synchronization.enabled || !Stability.Service.automation.enabled {
                            Text("Paused by recovery settings.")
                        }
                        Button("Check and sync now") { engine.refresh(db.container,manual:true) }.disabled(!engine.running)
                        ForEach(engine.ledger.links) { link in
                            VStack(alignment:.leading) {
                                Text(link.pair.taskTitle).font(.headline)
                                Text("Reminders • "+link.pair.reminderTitle)
                                Text(link.state.rawValue)
                                Text("Last matched "+link.checked.formatted()).font(.caption)
                                if link.failures >= 5 { Text("Automatic retries paused. Check and sync to retry.") }
                                Button("Unlink, keep both records",role:.destructive) { engine.unlink(link.id) }.buttonStyle(.borderless)
                            }.privacySensitive()
                        }
                    }
                }
                if let reminder,!linked {
                    Section("Choose an open task") {
                        TextField("Filter tasks",text:$filter)
                        ForEach(tasks.filter { !$0.isComplete && (filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter)) }) { task in
                            Button {
                                do {
                                    candidate = try engine.review(taskID:task.id,itemID:reminder,container:db.container)
                                    review = true
                                } catch { self.error = error.localizedDescription }
                            } label:{ VStack(alignment:.leading) { Text(task.title); Text(task.dueDate.formatted()).font(.caption) } }
                        }
                    }
                } else if engine.ledger.links.isEmpty { Text("Load the next seven days and select Link to existing task.") }
            }
        }
        .navigationTitle("Task links")
        .scrollDismissesKeyboard(.interactively)
        .onAppear { engine.load() }
        .confirmationDialog("Allow automatic completion in both apps?",isPresented:$review,titleVisibility:.visible,presenting:candidate) { pair in
            Button("Authorize this pair") {
                do {
                    try engine.approve(pair,container:db.container)
                    linked = true
                    error = ""
                } catch { self.error = error.localizedDescription }
            }
        } message:{ pair in
            Text("Compass • "+pair.taskTitle+"\nReminders • "+pair.reminderTitle+"\nShared lists may notify others. Unlink at any time to stop.")
        }
    }
}
