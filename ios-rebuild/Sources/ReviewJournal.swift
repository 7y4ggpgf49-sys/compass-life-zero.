import SwiftUI
import SwiftData

enum PreferenceCapture {
    @MainActor static func saveIfEnabled(_ input:String,in container:ModelContainer) {
        guard UserDefaults.standard.bool(forKey:"compass.preferences.capture"),
              input.count <= 160, !input.contains("?"), !input.contains("\n") else { return }
        let text = input.lowercased()
        guard text.hasPrefix("i prefer ") || text.hasPrefix("i like "),
              !text.contains(where:{ $0.isNumber || $0 == "@" }),
              !["password","token","secret","account","medical","address","ssn","key","pin","bank"].contains(where:{ text.contains($0) }) else { return }
        let context = ModelContext(container)
        let query = FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.content == input })
        guard (try? context.fetchCount(query)) == 0 else { return }
        context.insert(CompassMemory(title:"Conversation preference",content:input))
        do { try context.save() } catch { Stability.shared.mark(.saveFailed) }
    }
}

struct DailySuggestion: View {
    @AppStorage("compass.review.proactive") private var proactive = false
    @AppStorage("compass.review.dismiss") private var day = ""
    var body: some View {
        if proactive && day != DailyHabit.key(.now) {
            HStack {
                NavigationLink("Review today’s priorities") { ReviewJournal() }
                Spacer()
                Button("Dismiss today") { day = DailyHabit.key(.now) }
            }
        }
    }
}

struct ReviewJournal: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort:\CompassGoal.title) private var goals: [CompassGoal]
    @Query(filter:#Predicate<DailyRecord>{ $0.category == "Reflection" || $0.category == "Daily report" },sort:\DailyRecord.created,order:.reverse)
    private var records: [DailyRecord]
    @AppStorage("compass.review.proactive") private var proactive = false
    @AppStorage("compass.review.automatic") private var automatic = false
    @AppStorage("compass.review.dismiss") private var day = ""
    @State private var reflection = ""
    @State private var status = ""
    private static func summary(_ tasks:[CompassTask],_ goals:[CompassGoal]) -> String {
        let pending = tasks.filter { !$0.isComplete && ($0.dueDate < .now || Calendar.current.isDateInToday($0.dueDate)) }
        let active = goals.filter { !$0.isComplete }
        return ["Daily review • " + Date.now.formatted(date:.long,time:.omitted),
                "\(pending.count) due through today",
                pending.prefix(15).map { "• " + $0.title }.joined(separator:"\n"),
                "\(active.count) open goals",
                active.prefix(10).map { "• " + $0.title }.joined(separator:"\n")].joined(separator:"\n")
    }
    @MainActor static func prepare(_ container:ModelContainer) throws {
        try FridayPulse.process(container)
        guard UserDefaults.standard.bool(forKey:"compass.review.automatic") else { return }
        let key = "daily-report:" + DailyHabit.key(.now)
        let context = ModelContext(container)
        let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key })
        guard try context.fetchCount(query) == 0 else { return }
        let tasks = try context.fetch(FetchDescriptor<CompassTask>(sortBy:[SortDescriptor(\.dueDate)]))
        let goals = try context.fetch(FetchDescriptor<CompassGoal>(sortBy:[SortDescriptor(\.title)]))
        let row = DailyRecord("Daily report",summary(tasks,goals),0)
        row.sourceID = key
        context.insert(row)
        try context.save()
    }
    var body: some View {
        let report = Self.summary(tasks,goals)
        CompassForm("ReviewJournal",["Today", "Evening review", "History"]) {
            NavigationLink("Compare recent outcomes") { LifePulseDesk() }
            Section("Today") {
                NavigationLink("Priority review") { NativeDailyBriefingScreen() }
                Text(report).textSelection(.enabled)
                Button("Save report") { save("Daily report",report) }
                ShareLink("Export text report",item:report)
                Button("Print or save PDF") {
                    do {
                        let printer = UIPrintInteractionController.shared
                        printer.printingItem = try StudioDocument(text:report,pdf:true).data
                        printer.present(animated:true)
                    } catch { status = error.localizedDescription }
                }
                Toggle("Daily review suggestion on Home",isOn:$proactive)
                Button(day == DailyHabit.key(.now) ? "Show again" : "Acknowledge today") {
                    day = day == DailyHabit.key(.now) ? "" : DailyHabit.key(.now)
                }
                Toggle("Save a daily report when active",isOn:$automatic)
                Text("Automatic reports contain task and goal names and stay in Daily log until deleted.").font(.caption)
            }.id("Today")
            Section("Evening review") {
                TextField("What worked? What should change?",text:$reflection,axis:.vertical)
                Button("Save reflection") { save("Reflection",reflection) }
                    .disabled(reflection.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                NavigationLink("Set a measurable next action") { FollowUpEditor(seed:"") }
                NavigationLink("Complete or reopen actions") { TasksScreen() }
                Text(status)
            }.id("Evening review")
            Section("History") {
                ForEach(records) { row in
                    DisclosureGroup(row.category + " • " + row.created.formatted()) {
                        Text(row.note)
                        ShareLink(item:row.note)
                        Button("Remove",role:.destructive) { db.delete(row); commit() }
                    }
                }
            }.id("History")
        }.pageIdentity("ReviewJournal").navigationTitle("Daily review")
    }
    private func save(_ category:String,_ value:String) {
        db.insert(DailyRecord(category,String(value.prefix(12000)),0)); commit()
    }
    private func commit() {
        do { try db.save(); reflection = ""; status = "Saved." }
        catch { db.rollback(); status = error.localizedDescription }
    }
}

struct FollowUpEditor: View {
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var due = Date().addingTimeInterval(86400)
    @State private var error = ""
    init(seed:String) { _title = State(initialValue:seed) }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
            Label("Next action",systemImage:"arrow.turn.down.right").font(.headline)
            TextField("Specific next action",text:$title,axis:.vertical)
                .font(.title2).padding().compassCard()
            Text("\(title.count) of 240 characters").font(.caption)
            HStack {
                ForEach([1,3,7],id:\.self) { days in
                    Button("+\(days) d") {
                        due = Calendar.current.date(byAdding:.day,value:days,to:Date()) ?? due
                    }.accessibilityLabel("In \(days) days")
                }
            }.buttonStyle(.bordered)
            DatePicker("Due",selection:$due)
            Text(due,style:.relative).foregroundStyle(.secondary)
            Button("Save task") {
                db.insert(CompassTask(title:title,dueDate:due))
                do { try db.save(); dismiss() }
                catch { db.rollback(); self.error = error.localizedDescription }
            }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || title.count > 240)
            .compassAction()
            Text(error)
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("FollowUpEditor").navigationTitle("Follow-up")
    }
}
