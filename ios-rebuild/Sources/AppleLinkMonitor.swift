import SwiftUI
import SwiftData
import EventKit
import Combine

/// The task and reminder are the durable outboxes. Only completion moves
/// between them. Replaying after interruption compares both current values.
@MainActor final class AppleReminderLinks: ObservableObject {
    static let shared = AppleReminderLinks()
    typealias Policy = ReminderLinkPolicy
    @Published private(set) var ledger = Policy()
    @Published private(set) var message = ""
    @Published private(set) var readable = false
    private let url = DeviceEnvelope.file("AppleReminderLinks.v1")
    private(set) lazy var store = EKEventStore()
    private var retry: Task<Void,Never>?
    private var syncing = false
    var running:Bool {
        readable && !ledger.paused && !ledger.links.isEmpty && Stability.Service.synchronization.enabled &&
        Stability.Service.automation.enabled && UIApplication.shared.applicationState == .active
    }
    func load() {
        guard !readable else { return }
        do {
            let restored = try DeviceEnvelope.load(Policy.self,from:url) ?? Policy()
            guard restored.valid else { throw CocoaError(.fileReadCorruptFile) }
            ledger = restored
            readable = true
            message = ""
        } catch { message = "Unlock iPhone and retry. Saved links are protected and unchanged." }
    }
    private func persist(_ next:Policy) throws {
        guard readable, next.valid else { throw CocoaError(.fileReadCorruptFile) }
        do {
            try DeviceEnvelope.save(next,to:url)
            ledger = next
        } catch {
            readable = false
            message = "Save interrupted. Reload links before retrying."
            retry?.cancel()
            throw error
        }
    }
    func pause(_ value:Bool) {
        retry?.cancel()
        var next = ledger
        next.paused = value
        do { try persist(next); message = value ? "Links paused on this iPhone." : "Links enabled." }
        catch { message = "Could not save the pause setting. Check storage and reload." }
    }
    func unlink(_ id:UUID) {
        var next = ledger
        next.links.removeAll { $0.id == id }
        do { try persist(next); message = "Unlinked. Both records remain." }
        catch { message = "Unlink could not be verified. Reload and review." }
    }

    private func task(_ id:UUID,_ db:ModelContext) throws -> CompassTask? {
        let rows = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == id }))
        return rows.count == 1 ? rows.first : nil
    }
    private func endpoint(_ task:CompassTask,_ item:EKReminder) -> Policy.Endpoint? {
        guard let list = item.calendar, let source = list.source else { return nil }
        return .init(task:task.id,reminder:item.calendarItemIdentifier,source:source.sourceIdentifier,
                     list:list.calendarIdentifier,taskTitle:task.title,reminderTitle:item.title ?? "",
                     taskDue:task.dueDate,reminderDue:item.dueDateComponents)
    }
    private func eligible(_ item:EKReminder,_ id:UUID,_ db:ModelContext) throws -> Bool {
        guard item.calendar?.allowsContentModifications == true, !item.hasRecurrenceRules else { return false }
        let plans = try db.fetch(FetchDescriptor<TaskPlan>(predicate:#Predicate { $0.taskID == id }))
        return plans.count <= 1 && (plans.first?.repeatDays ?? 0) == 0
    }
    func review(taskID:UUID,itemID:String,container:ModelContainer) throws -> Policy.Endpoint {
        let db = ModelContext(container)
        guard readable, EKEventStore.authorizationStatus(for:.reminder) == .fullAccess,
              let row = try task(taskID,db), !row.isComplete,
              let item = store.calendarItem(withIdentifier:itemID) as? EKReminder,!item.isCompleted,
              try eligible(item,row.id,db),let pair = endpoint(row,item) else {
            throw TaskProgress.Problem("Choose open, non-repeating records and a writable Reminders list. Refresh if the records changed.")
        }
        return pair
    }
    func approve(_ pair:Policy.Endpoint,container:ModelContainer) throws {
        guard try review(taskID:pair.task,itemID:pair.reminder,container:container) == pair else {
            throw TaskProgress.Problem("The selection changed. Review it again.")
        }
        var next = ledger
        do { try next.add(pair,now:Date()) }
        catch { throw TaskProgress.Problem("One of these records is already linked or the 32-link limit was reached.") }
        try persist(next)
        message = "Completion link saved on this iPhone."
    }
    private func reconcile(_ link:inout Policy.Link,container:ModelContainer) throws -> Policy.State {
        guard EKEventStore.authorizationStatus(for:.reminder) == .fullAccess else { return .restricted }
        let db = ModelContext(container)
        guard let row = try task(link.id,db),let item = store.calendarItem(withIdentifier:link.pair.reminder) as? EKReminder else { return .missing }
        let decision = Policy.reconcile(link,endpoint:endpoint(row,item),local:row.isComplete,apple:item.isCompleted,
                                        allowed:try eligible(item,row.id,db))
        switch decision {
        case .matched(let done): link.completed = done; return .matched
        case .stop(let reason): return reason
        case .completeTask:
            do { try TaskProgress.toggle(row,context:db) }
            catch is TaskProgress.Problem { return .dependency }
        case .completeReminder:
            item.isCompleted = true
            do { try store.save(item,commit:true) }
            catch { item.reset(); throw error }
        }
        let check = EKEventStore()
        guard let saved = try task(link.id,ModelContext(container)), saved.isComplete,
              let observed = check.calendarItem(withIdentifier:link.pair.reminder) as? EKReminder,
              observed.isCompleted,endpoint(saved,observed) == link.pair else { return .pending }
        link.completed = true
        return .matched
    }
    func refresh(_ container:ModelContainer,manual:Bool = false) {
        load()
        guard running, !syncing else { return }
        if !manual && FridayLivingLayer.conserve { return }
        retry?.cancel()
        syncing = true
        defer { syncing = false }
        var next = ledger
        for i in next.links.indices where next.links[i].ready(Date(),manual:manual) {
            let previous = next.links[i].state
            let result = (try? reconcile(&next.links[i],container:container)) ?? .pending
            // Avoid a protected-file write for every unrelated database save.
            if manual || result == .pending || previous != result || next.links[i].completed != ledger.links[i].completed {
                next.links[i].mark(result,now:Date())
            }
        }
        if next != ledger {
            do { try persist(next) } catch { return }
        }
        let unresolved = next.links.filter { $0.state != .matched }.count
        let summary = unresolved == 0 ? "Completion matched in Compass and local Apple Reminders." : "\(unresolved) link(s) need review or retry."
        if message != summary { message = summary }
        if let due = next.links.filter({ $0.failures < 5 }).compactMap(\.nextAttempt).min() {
            retry = Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(max(1,min(480,due.timeIntervalSinceNow)))) } catch { return }
                self?.refresh(container)
            }
        }
    }
    func suspend() { retry?.cancel(); retry = nil }
}

struct AppleLinkMonitor:ViewModifier {
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var engine = AppleReminderLinks.shared
    @AppStorage("recovery.pause.synchronization") private var stopped = false
    @AppStorage("recovery.pause.automation") private var automationOff = false
    @State private var revision = UUID()
    func body(content:Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged).receive(on:RunLoop.main)) { _ in
                if engine.running { revision = UUID() }
            }
            .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave).receive(on:RunLoop.main)) { note in
                if let source = note.object as? ModelContext, source.container === db.container, engine.running { revision = UUID() }
            }
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in revision = UUID() }
            .onChange(of:phase == .active && !stopped && !automationOff) { _,active in
                if !active { engine.suspend() }
                revision = UUID()
            }
            .task(id:revision) {
                guard phase == .active, !stopped, !automationOff, !ProcessInfo.processInfo.arguments.contains("-FridayCheck") else { return }
                do { try await Task.sleep(for:.milliseconds(700)) } catch { return }
                engine.refresh(db.container)
            }
            .onDisappear { engine.suspend() }
    }
}

/// Never trigger a new permission prompt from a passive foreground refresh.
struct AppleCalendarRefresh:ViewModifier {
    @ObservedObject var service:CompassCalendar
    let editing:Bool
    @Environment(\.scenePhase) private var phase
    @State private var revision = UUID()
    func body(content:Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged,object:service.store).receive(on:RunLoop.main)) { _ in revision = UUID() }
            .onChange(of:phase) { _,_ in revision = UUID() }
            .onChange(of:editing) { _,_ in revision = UUID() }
            .task(id:revision) {
                guard !editing,phase == .active,Stability.Service.synchronization.enabled else { return }
                do { try await Task.sleep(for:.milliseconds(550)) } catch { return }
                guard EKEventStore.authorizationStatus(for:.event) == .fullAccess else { return }
                await service.requestAndLoad()
            }
    }
}
