import SwiftUI
import SwiftData
import Charts

struct CapacityPlanner: View {
    struct Change: Identifiable, Equatable {
        let id: UUID
        let title: String
        let old, new: Date
    }
    @Environment(\.modelContext) private var db
    @State private var capacity = 3
    @State private var preview = [Change]()
    @State private var status = ""
    @State private var confirm = false
    @State private var day = Date.distantPast

    private func plan(_ items:[CompassTask],today:Date) -> ([Change],Int) {
        let calendar = Calendar.current
        let dates = (0..<7).compactMap { calendar.date(byAdding:.day,value:$0,to:today) }
        var counts = [Date:Int]()
        let pending = items.filter { !$0.isComplete }
        for task in pending { counts[calendar.startOfDay(for:task.dueDate),default:0] += 1 }
        let queue = pending.filter { $0.dueDate < today }.sorted {
            $0.dueDate == $1.dueDate ? $0.id.uuidString < $1.id.uuidString : $0.dueDate < $1.dueDate
        }
        var changes = [Change]()
        for task in queue {
            guard let date = dates.first(where:{ counts[$0,default:0] < capacity }) else { break }
            let time = calendar.dateComponents([.hour,.minute],from:task.dueDate)
            guard let moved = calendar.date(bySettingHour:time.hour ?? 9,minute:time.minute ?? 0,second:0,of:date),
                  calendar.isDate(moved,inSameDayAs:date) else { continue }
            changes.append(Change(id:task.id,title:task.title,old:task.dueDate,new:moved))
            counts[date,default:0] += 1
        }
        return (changes,queue.count - changes.count)
    }
    var body: some View {
        CompassForm {
            if !preview.isEmpty {
                let days = Dictionary(grouping:preview) { Calendar.current.startOfDay(for:$0.new) }
                VStack(alignment:.leading) {
                    Text("Proposed moves per day").font(.headline)
                    ForEach(days.keys.sorted(),id:\.self) { date in
                        let count = days[date]?.count ?? 0
                        ProgressView(value:Double(count),total:Double(max(count,capacity))) {
                            Text(date,style:.date)
                        } currentValueLabel: { Text(String(count)) }
                    }
                }.padding().compassCard()
            }
            Text("Spread overdue tasks across the next seven days, counting existing open tasks. Original clock times are kept where possible, even if already past today. Alerts and calendar events stay unchanged.")
            Stepper("Daily capacity • \(capacity)",value:$capacity,in:1...20)
                .onChange(of:capacity) { _,_ in preview = []; status = "" }
            Button("Review proposed dates") { refresh(apply:false) }
            Text(status)
            ForEach(preview) { change in
                VStack(alignment:.leading) {
                    Text(change.title)
                    Text(change.old.formatted()+" → "+change.new.formatted()).font(.caption)
                }
            }
            Button("Apply reviewed dates") { confirm = true }.disabled(preview.isEmpty)
        }.pageIdentity("CapacityPlanner").navigationTitle("Plan overdue tasks")
        .confirmationDialog("Move \(preview.count) tasks?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Move reviewed tasks") { refresh(apply:true) }
        }
    }
    private func refresh(apply:Bool) {
        do {
            let context = ModelContext(db.container)
            context.autosaveEnabled = false
            let tasks = try context.fetch(FetchDescriptor<CompassTask>())
            let today = Calendar.current.startOfDay(for:.now)
            let (changes,left) = plan(tasks,today:today)
            if !apply {
                preview = changes; day = today
                status = "\(changes.count) proposed • \(left) outside capacity"
                return
            }
            guard day == today, !changes.isEmpty, changes == preview else { preview = []; status = "Schedule changed. Review again."; return }
            for change in changes {
                let matches = tasks.filter { $0.id == change.id }
                guard matches.count == 1, let task = matches.first else { throw CocoaError(.fileReadCorruptFile) }
                task.dueDate = change.new
                task.updatedAt = .now
            }
            try context.save()
            preview = []; status = "Moved \(changes.count) tasks."
        } catch { preview = []; status = error.localizedDescription }
    }
}

struct CashWindow: View {
    @Query(filter:#Predicate<DailyRecord>{ $0.category == "Income" || $0.category == "Expense" })
    private var entries:[DailyRecord]
    @AppStorage("saved.CapacityPlanner.days") private var days = 7
    private struct Day: Identifiable {
        let id: Date
        let income, spending: Double
    }
    private var series:[Day] {
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.startOfDay(for:now)
        let grouped = Dictionary(grouping:entries.filter { $0.created <= now },by:{ calendar.startOfDay(for:$0.created) })
        return ((1-days)...0).compactMap { index in
            guard let date = calendar.date(byAdding:.day,value:index,to:start) else { return nil }
            let rows = grouped[date] ?? []
            func total(_ kind:String) -> Double { rows.filter { $0.category == kind }.reduce(0.0) { $0 + Double($1.amount)/100 } }
            return Day(id:date,income:total("Income"),spending:total("Expense"))
        }
    }
    var body: some View {
        let rows = series
        CompassList {
            Picker("Range",selection:$days) { Text("7 days").tag(7); Text("30 days").tag(30) }.pickerStyle(.segmented)
            Chart(rows) { day in
                BarMark(x:.value("Date",day.id,unit:.day),y:.value("Income",day.income)).foregroundStyle(.mint)
                BarMark(x:.value("Date",day.id,unit:.day),y:.value("Outflow",-day.spending)).foregroundStyle(.orange)
            }.frame(height:190)
            LabeledContent("Recorded net",value:rows.reduce(0.0){$0+$1.income-$1.spending}.formatted(.currency(code:"USD")))
            ForEach(rows.reversed()) { day in
                VStack(alignment:.leading) {
                    Text(day.id.formatted(date:.abbreviated,time:.omitted))
                    Text("In \(day.income,format:.currency(code:"USD")) • Out \(day.spending,format:.currency(code:"USD"))").font(.caption)
                }
            }
        }.pageIdentity("CashWindow").navigationTitle("Recorded cash flow")
    }
}
