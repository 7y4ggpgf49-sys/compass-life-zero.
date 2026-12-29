import SwiftUI
import SwiftData
import UserNotifications
import Charts

struct VitalCoach: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @Query(sort:\CompassRoutine.title) private var routines:[CompassRoutine]
    @Query private var tasks:[CompassTask]
    @AppStorage("vital.monitor.money") private var money = false
    @AppStorage("vital.monitor.goals") private var goals = false
    @AppStorage("vital.monitor.plan") private var plan = false
    @AppStorage("vital.monitor.optimize") private var optimize = false
    @AppStorage("vital.monitor.notify") private var notify = false
    @AppStorage("vital.monitor.bg") private var background = false
    @AppStorage("vital.monitor.status") private var status = ""
    @State private var approved = Set(UserDefaults.standard.stringArray(forKey:"vital.monitor.routines") ?? [])
    @State private var result = ""
    @State private var confirm = false
    private var enabled:Bool { money || goals || plan || optimize }
    private var options:[Bool] { [money,goals,plan,optimize,notify,background] }
    var body:some View {
        CompassForm("VitalCoach",["On-device monitoring", "Review history"]) {
            Section("On-device monitoring") {
                Toggle("Watch expenses, income, bills and savings",isOn:$money)
                Toggle("Watch goal pace and deadlines",isOn:$goals)
                Toggle("Adjust my improvement plan",isOn:$plan)
                Text("Checks saved records about every five minutes while open. Reviews and plans stay in Daily log and encrypted backups. The plan adapts to tasks, habits, mood, learning, nutrition and training plus any enabled checks.").font(.caption)
                Toggle("Allow checks during iOS refresh",isOn:$background).disabled(!enabled)
                Toggle("Alert me about action items",isOn:$notify).disabled(!money && !goals)
                if notify {
                    Text("One private alert per day for financial or goal warnings. Uses Reminders permission, sound and quiet hours.").font(.caption)
                    NavigationLink("Review notification access") { NativeAlerts() }
                }
                Button("Refresh results now") { refresh() }.disabled(!enabled)
                if !status.isEmpty { Text(status) }
                if !result.isEmpty { Text(result) }
            }.id("On-device monitoring")
            if money || goals {
                Section("Action items") {
                    if let row = rows.first(where:{ $0.category == "Progress review" && Calendar.current.isDateInToday($0.created) }) {
                        Text(row.note)
                    }
                    NavigationLink("Review spending signals") { VitalSignals() }
                    NavigationLink("Update goal progress") { GoalDesk() }
                }
            }
            if plan { planSection }
            timing
            Section("Review history") {
                ForEach(Array(rows.filter { ["Adaptive plan","Progress review"].contains($0.category) }.prefix(14))) { row in
                    DisclosureGroup(row.category + " · " + row.created.formatted(date:.abbreviated,time:.omitted)) { Text(row.note) }
                }
            }.id("Review history")
        }.pageIdentity("VitalCoach").navigationTitle("Progress coach")
        .onChange(of:notify) { _,on in
            if on {
                Task {
                    let hub = AlertHub.shared
                    if !hub.allowed { await hub.request() }
                    if !hub.allowed || !hub.isEnabled(.reminder) {
                        result = "Enable notifications and Reminders in Focus and alerts."
                    } else { refresh() }
                }
            }
        }
        .onChange(of:options) { _,_ in
            if !money && !goals { notify = false }
            if !enabled { background = false }
            if !notify { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:[VitalMonitor.notice]) }
            RoutineRefresh.schedule()
            refresh()
        }
        .confirmationDialog("Allow automatic schedule changes for selected routines?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Enable automatic adjustments") { optimize = true }
        }
    }
    private func refresh() {
        Task { await VitalMonitor.check(db.container,background:false,force:true) }
    }
    private var planSection:some View {
        Section("Next seven days") {
            if let row = rows.first(where:{ $0.category == "Adaptive plan" && Calendar.current.isDateInToday($0.created) }) {
                let lines = row.note.components(separatedBy:"\n")
                ForEach(lines.indices,id:\.self) { index in
                    let item = lines[index]
                    DisclosureGroup(item) {
                        Button("Add checkpoint for tomorrow") {
                            let due = Calendar.current.date(byAdding:.day,value:1,to:Date()) ?? Date()
                            guard !tasks.contains(where:{ $0.title == item && !$0.isComplete }) else { result = "Already in Tasks."; return }
                            db.insert(CompassTask(title:item,dueDate:due))
                            _ = Vital.save(db,status:&result)
                        }
                    }
                }
                Text("Automatically updated from recorded results. Adding a checkpoint creates a task which may sync with other devices.").font(.caption)
            }
            NavigationLink("Explore behavior patterns") { VitalPatterns() }
        }
    }
    private var timing:some View {
        Section("Optimize recurring routines") {
            Text("Choose routines below. Compass can shift a start by up to two hours on the same day to avoid open tasks and other routines or favor hours when you complete tasks. Checks only the next 24 hours. Changes also shift future repeats. Calendar, manual and sequential routines are excluded.").font(.footnote)
            ForEach(routines.filter { $0.interval > 0 && $0.manualOnly != true }) { routine in
                Toggle(routine.title,isOn:Binding(get:{ approved.contains(routine.id.uuidString) },set:{ on in
                    if on { approved.insert(routine.id.uuidString) } else { approved.remove(routine.id.uuidString) }
                    UserDefaults.standard.set(Array(approved),forKey:"vital.monitor.routines")
                    if approved.isEmpty { optimize = false }
                }))
            }
            Button(optimize ? "Stop automatic adjustments" : "Enable selected routines") {
                if optimize { optimize = false } else { confirm = true }
            }.disabled(approved.isEmpty && !optimize)
            NavigationLink("Manage routines") { RoutineDesk() }
            ForEach(Array(rows.filter { $0.category == "Routine adjustment" }.prefix(10))) { row in
                VStack(alignment:.leading) {
                    Text(row.note)
                    if let tags = row.documentTags, tags.count == 4, let before = Double(tags[2]),let after = Double(tags[3]),
                       let routine = routines.first(where:{ $0.id.uuidString == tags[1] }),
                       routine.next.timeIntervalSince1970 == after, before > Date.now.timeIntervalSince1970 {
                        Button("Undo this shift") {
                            guard routine.next.timeIntervalSince1970 == after, before > Date.now.timeIntervalSince1970 else { return }
                            routine.next = Date(timeIntervalSince1970:before)
                            row.note += " · undone"
                            _ = Vital.save(db,status:&result)
                        }
                    }
                }
            }
        }
    }
}

struct VitalSignals: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @AppStorage("vital.monitor.minimum") private var minimum = 1000
    @State private var status = ""
    var body:some View {
        let flags = VitalMonitor.flags(rows,now:.now)
        CompassForm("VitalSignals",["Compare 28 days with the prior 28", "Excluded descriptions"]) {
            HStack {
                Label("\(flags.count) review flags",systemImage:"waveform.path.ecg").font(.headline)
                Spacer()
                Text(Vital.usd(minimum)).monospacedDigit()
            }.padding().compassCard()
            Section("Compare 28 days with the prior 28") {
                Stepper("Review from " + Vital.usd(minimum),value:$minimum,in:500...100000,step:500)
                Text("Descriptions group purchases. Flags highlight possible duplicates, rising costs, new large charges and frequent spending. Check whether each is essential. No payment is canceled.").font(.footnote)
                if !status.isEmpty { Text(status) }
                if flags.isEmpty { Text("No matching patterns at this threshold.") }
            }.id("Compare 28 days with the prior 28")
            ForEach(flags) { flag in
                Section(flag.id) {
                    Text(flag.reasons.joined(separator:" · "))
                    LabeledContent("This period · \(flag.count) charges",value:Vital.usd(flag.total))
                    LabeledContent("Previous period",value:Vital.usd(flag.prior))
                    LabeledContent("Possible saving if one skipped",value:Vital.usd(flag.example))
                    Button("Treat as essential") { _ = Vital.save(db,[DailyRecord("Essential merchant",flag.id,0)],status:&status) }
                }
            }
            Section("Excluded descriptions") {
                ForEach(rows.filter { $0.category == "Essential merchant" }) { row in
                    Button("Monitor " + row.note) { db.delete(row); _ = Vital.save(db,status:&status) }
                }
            }.id("Excluded descriptions")
        }.pageIdentity("VitalSignals").navigationTitle("Spending review")
    }
}

struct VitalPatterns: View {
    @Query(sort:\DailyRecord.created) private var rows:[DailyRecord]
    @State private var days = 28
    @State private var hours = 7
    private func groups(_ kind:String) -> [Date:[DailyRecord]] {
        let start = Vital.start(days)
        return Dictionary(grouping:rows.filter { $0.created >= start && $0.created <= Date() && $0.category == kind }) {
            Calendar.current.startOfDay(for:$0.created)
        }
    }
    var body:some View {
        let moods = groups("Mood (1–10)").mapValues { Double($0.reduce(0) { $0 + $1.amount }) / Double($0.count) }
        CompassForm {
            Picker("Days",selection:$days) { ForEach([14,28,56,90],id:\.self) { Text(String($0)).tag($0) } }
            Stepper("Sleep threshold · \(hours) h",value:$hours,in:4...12)
            Text("Compares mean daily mood above and below each activity threshold. Requires three logged days per group. Missing logs are excluded. Associations cannot establish cause.").font(.footnote)
            ForEach(["Sleep (min)","Training (min)","Work (min)","Smoking (sessions)","Water (oz)"],id:\.self) { name in
                let amounts = groups(name).mapValues { Double($0.reduce(0) { $0 + $1.amount }) }
                let cutoff = threshold(name)
                Section(name + " · \(cutoff)") {
                    Text(VitalAnalysis.compare(moods,amounts,split:Double(cutoff)) ?? "More paired observations needed.")
                }
            }
            triggers(moods)
            NavigationLink("Emotional triggers and reflection") { VitalMind() }
            NavigationLink("Habit patterns") { VitalHabits() }
        }.pageIdentity("VitalPatterns").navigationTitle("Behavior patterns")
    }
    private func triggers(_ moods:[Date:Double]) -> some View {
        let logs = groups("Mood (1–10)").values.flatMap { $0 }.filter { $0.note.hasPrefix("Trigger · ") }
        let tagged = Dictionary(grouping:logs) { VitalAnalysis.merchant(String($0.note.dropFirst("Trigger · ".count))) }
        let names = tagged.keys.filter { (tagged[$0]?.count ?? 0) >= 3 }.sorted()
        return Section("Mood over recorded days") {
            if !moods.isEmpty {
                Chart(moods.keys.sorted(),id:\.self) { day in
                    PointMark(x:.value("Day",day),y:.value("Mean mood",moods[day] ?? 0))
                        .foregroundStyle(Atlas.accent)
                }.chartYScale(domain:0...10).frame(height:150)
            }
            Text("Situations recorded at least three times, compared to other tagged check-ins.").font(.caption)
            if names.isEmpty { Text("Tag additional situations to compare patterns.") }
            ForEach(names,id:\.self) { name in
                let examples = tagged[name] ?? []
                let others = logs.count-examples.count
                let mean = Double(examples.reduce(0) { $0 + $1.amount }) / Double(max(1,examples.count))
                VStack(alignment:.leading) {
                    Text(name).font(.headline).fridayLens()
                    Text("Mean mood " + Vital.decimal(mean) + " · \(examples.count) check-ins")
                    if others >= 3 {
                        let baseline = Double(logs.reduce(0) { $0 + $1.amount } - examples.reduce(0) { $0 + $1.amount }) / Double(others)
                        Text("Other situations averaged " + Vital.decimal(baseline))
                        if mean < baseline-1 { Text("Consider planning a short pause or asking for support around this situation.") }
                    }
                }
            }
        }
    }
    private func threshold(_ name:String) -> Int {
        switch name {
        case "Sleep (min)": return hours*60
        case "Training (min)": return 30
        case "Work (min)": return 480
        case "Smoking (sessions)": return 3
        default: return 64
        }
    }
}
