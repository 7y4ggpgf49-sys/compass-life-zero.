import SwiftUI
import SwiftData

struct LifeRecordReview:View {
    let session:LifeInterview
    let change:(LifeInterview)->Bool
    @Environment(\.modelContext) private var db
    @State private var notice = ""
    @State private var removal:LifeCreation?
    @State private var addition:LifeCreation?
    private var journal:[LifeCreation] { session.pendingRecords ?? [] }
    var body:some View {
        let candidates = LifeCreation.proposed(session).filter { candidate in !journal.contains(where:{$0.matches(candidate)}) }
        if !candidates.isEmpty || !journal.isEmpty {
            DisclosureGroup("Create bills and habits") {
                Text("Only confirmed details appear here. Bill alerts use your current notification settings. No payments are made.").font(.caption)
                ForEach(candidates,id:\.kind) { item in
                    Text(item.summary)
                    Button("Review new "+item.kind.rawValue) { addition = item }
                }
                ForEach(journal) { item in
                    Text("Creation history · "+item.summary)
                    Button("Undo or check interrupted save") { removal = item }
                    Button("Keep record and forget undo") { forget(item) }
                }
                if !notice.isEmpty { Text(notice) }
            }.padding().compassCard()
            .confirmationDialog("Save a new local record?",isPresented:Binding(get:{addition != nil},set:{if !$0 { addition = nil }}),presenting:addition) { item in
                Button("Create "+item.kind.rawValue) { commit(item,undo:false) }
            } message: { item in Text(item.summary) }
            .confirmationDialog("Remove this setup record only if unchanged?",isPresented:Binding(get:{removal != nil},set:{if !$0 { removal = nil }}),presenting:removal) { item in
                Button("Undo creation",role:.destructive) { commit(item,undo:true) }
            } message: { item in Text(item.summary) }
        }
    }
    private func forget(_ item:LifeCreation) {
        var copy = session
        copy.pendingRecords = journal.filter{$0.id != item.id}
        if change(copy) { notice = "Undo entry cleared." }
    }
    private func commit(_ item:LifeCreation,undo:Bool) {
        do {
            guard try LifeStorage.read()?.revision == session.revision, !db.hasChanges else { throw LifeIssue.stale }
            if undo {
                guard journal.contains(item) else { throw LifeIssue.stale }
            } else {
                guard LifeCreation.proposed(session).contains(where:{$0.matches(item)}),
                      !journal.contains(where:{$0.matches(item)}) else { throw LifeIssue.stale }
            }
            let tx = ModelContext(db.container)
            tx.autosaveEnabled = false
            try LifeRecordTransaction.stage(item,in:tx,undo:undo)
            if !undo {
                var copy = session
                copy.pendingRecords = journal+[item]
                guard change(copy) else { return }
            }
            try tx.save()
            guard try LifeRecordTransaction.present(item,in:ModelContext(db.container)) != undo else { throw LifeIssue.stale }
            if undo { forget(item) }
            notice = undo ? "No matching setup record remains." : "Saved in "+(item.kind == .habit ? "Habits." : "Bills.")
            if item.kind == .bill { Task { await AlertHub.shared.refresh() } }
        } catch { notice = "Check for a duplicate, unsaved edit or changed record. "+error.localizedDescription }
    }
}

@MainActor enum LifeRecordTransaction {
    static func present(_ item:LifeCreation,in db:ModelContext) throws -> Bool {
        switch item.kind {
        case .bill:return try db.fetch(FetchDescriptor<CompassBill>()).contains{$0.id == item.id.uuidString}
        case .habit:return try db.fetch(FetchDescriptor<DailyHabit>()).contains{$0.id == item.id}
        }
    }
    static func stage(_ item:LifeCreation,in db:ModelContext,undo:Bool) throws {
        func same(_ title:String) -> Bool { title.localizedCaseInsensitiveCompare(item.title) == .orderedSame }
        switch item.kind {
        case .bill:
            guard let due = item.due,let frequency = item.frequency else { throw LifeIssue.invalid }
            let all = try db.fetch(FetchDescriptor<CompassBill>())
            if undo {
                guard let b = all.first(where:{$0.id == item.id.uuidString}) else { return }
                guard b.title == item.title,b.due == due,b.cents == item.units,b.frequency == frequency,
                      !b.paid,b.paidDate == nil,b.actualPaid == nil,b.category == "Bills & utilities",
                      b.anchor == Calendar(identifier:.gregorian).component(.day,from:due) else { throw LifeIssue.stale }
                db.delete(b)
            } else {
                guard !all.contains(where:{$0.id == item.id.uuidString || (same($0.title) && (!$0.paid || Calendar.current.isDate($0.due,inSameDayAs:due)))}) else { throw LifeIssue.stale }
                db.insert(CompassBill(id:item.id.uuidString,title:item.title,cents:item.units,due:due,frequency:frequency))
            }
        case .habit:
            let all = try db.fetch(FetchDescriptor<DailyHabit>())
            if undo {
                guard let h = all.first(where:{$0.id == item.id}) else { return }
                guard h.days.isEmpty,h.target == item.units,h.title == item.title,h.area == "Discipline" else { throw LifeIssue.stale }
                db.delete(h)
            } else {
                guard !all.contains(where:{$0.id == item.id || same($0.title)}) else { throw LifeIssue.stale }
                let h = DailyHabit(title:item.title,target:item.units); h.id = item.id
                db.insert(h)
            }
        }
    }
}
