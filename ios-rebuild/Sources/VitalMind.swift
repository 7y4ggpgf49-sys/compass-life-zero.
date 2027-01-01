import SwiftData
import SwiftUI

struct VitalMind: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @State private var trigger = ""
    @State private var mood = 5
    @State private var answer = ""
    @State private var status = ""
    @State private var hours = 7
    private var month:[DailyRecord] { rows.filter { $0.created >= Vital.start(30) && $0.created <= Date() } }
    private var moods:[DailyRecord] { month.filter { $0.category == "Mood (1–10)" && (1...10).contains($0.amount) } }
    private var patterns:[String] {
        let groups = Dictionary(grouping:moods.filter { $0.note.hasPrefix("Trigger · ") }) { String($0.note.dropFirst(10)).lowercased() }
        return groups.keys.sorted().map { key in
            let values = groups[key] ?? []
            return key + " · \(values.count) check-ins · mean mood " + mean(values.map { Double($0.amount) })
        }
    }
    private func mean(_ values:[Double]) -> String {
        values.isEmpty ? "No data" : Vital.decimal(values.reduce(0,+)/Double(values.count))
    }
    private var prompt:String {
        if mood <= 4 { return "What felt hard about \(trigger.isEmpty ? "today" : trigger), and what small support might help?" }
        if mood >= 8 { return "What helped you feel good, and how could you make room for it again?" }
        return "What changed your energy today, and what would you try differently tomorrow?"
    }
    var body:some View {
        CompassForm("VitalMind",["Check in", "Situations · past 30 days"]) {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(1...10,id:\.self) { score in
                        Button { mood = score } label: {
                            Text(String(score)).frame(width:44,height:44)
                                .background(mood == score ? Color.accentColor.opacity(0.2) : Color.clear,in:Circle())
                        }.buttonStyle(.plain).accessibilityLabel("Mood \(score) of 10")
                        .accessibilityAddTraits(mood == score ? .isSelected : [])
                    }
                }
            }
            if !status.isEmpty { Text(status) }
            Section("Check in") {
                Stepper("Mood · \(mood)/10",value:$mood,in:1...10)
                TextField("Situation or emotional trigger",text:$trigger).guideField("Situation or emotional trigger",empty:trigger.isEmpty)
                Text(prompt)
                TextField("Optional journal reflection",text:$answer,axis:.vertical)
                Button("Save mood and reflection") {
                    var entries = [DailyRecord("Mood (1–10)","Trigger · " + Vital.clean(trigger),mood)]
                    if !Vital.clean(answer).isEmpty { entries.append(DailyRecord("Journal",prompt + "\n" + answer,0)) }
                    if Vital.save(db,entries,status:&status) { answer = ""; trigger = "" }
                }.disabled(Vital.clean(trigger).isEmpty)
                NavigationLink("Breathing and grounding") { VitalPause() }
            }.id("Check in")
            Section("Situations · past 30 days") {
                if patterns.isEmpty { Text("Tag check-ins above to compare repeated situations.") }
                ForEach(patterns,id:\.self) { Text($0) }
                let weekends = moods.filter { Calendar.current.isDateInWeekend($0.created) }
                let weekdays = moods.filter { !Calendar.current.isDateInWeekend($0.created) }
                LabeledContent("Weekend mood",value:mean(weekends.map { Double($0.amount) }))
                LabeledContent("Weekday mood",value:mean(weekdays.map { Double($0.amount) }))
            }.id("Situations · past 30 days")
            relationship
        }.pageIdentity("VitalMind").navigationTitle("Mood patterns").scrollDismissesKeyboard(.interactively)
    }
    private var relationship:some View {
        let sleep = Dictionary(grouping:month.filter { $0.category == "Sleep (min)" }) { DailyHabit.key($0.created) }
        let daily = Dictionary(grouping:moods) { DailyHabit.key($0.created) }
        var short = [Double](), long = [Double]()
        for (key,samples) in daily {
            guard let rest = sleep[key] else { continue }
            let rating = Double(samples.reduce(0) { $0 + $1.amount }) / Double(samples.count)
            if rest.reduce(0,{ $0 + $1.amount }) < hours*60 { short.append(rating) }
            else { long.append(rating) }
        }
        return Section("Sleep and mood · 30 days") {
            Stepper("Compare at \(hours) hours",value:$hours,in:1...14)
            LabeledContent("Less sleep · \(short.count) days",value:mean(short))
            LabeledContent("At least \(hours) h · \(long.count) days",value:mean(long))
            Text("Mean mood on dates with both logs. Multiple check-ins are averaged per day. Same-day associations do not establish cause.").font(.caption)
            NavigationLink("Log sleep in minutes") { DailyBook(category:"Sleep (min)") }
        }
    }
}

struct VitalPause: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.modelContext) private var db
    @State private var running = false
    @State private var second = 0
    @State private var step = 0
    @State private var status = ""
    private let cues = ["Notice five things you see.","Notice four textures you can feel.","Listen for three sounds.","Notice two scents.","Notice one taste or take a sip of water."]
    var body:some View {
        CompassForm("VitalPause",["One minute of breathing", "Grounding"]) {
            if !status.isEmpty { Text(status) }
            Section("One minute of breathing") {
                Text("Sit comfortably. Breathe gently without holding. Return to your normal rhythm or stop if uncomfortable.")
                if running {
                    VStack(spacing:12) {
                        ZStack {
                            Circle().stroke(.teal.opacity(0.25),lineWidth:3)
                            Circle().fill(.teal.opacity(0.35))
                                .scaleEffect(reduce ? 1.0 : 0.45 + 0.55 * (second%10 < 4 ? Double(second%10)/4 : Double(10-second%10)/6))
                                .animation(reduce ? nil : .linear(duration:1),value:second)
                            Text("\(min(6,1+second/10)) / 6").font(.title2.monospacedDigit())
                        }.frame(width:140,height:140).accessibilityLabel("Cycle \(min(6,1+second/10)) of six")
                        Text(second%10 < 4 ? "Breathe in gently" : "Breathe out slowly").font(.title2)
                        ProgressView(value:(second%10 < 4 ? Double(second%10)/4 : Double(10-second%10)/6),total:1)
                            .animation(reduce ? nil : .linear(duration:0.8),value:second)
                        Text("\(60-second) seconds remaining").monospacedDigit()
                    }
                }
                Button(running ? "Stop" : "Begin six cycles") {
                    second = 0
                    running.toggle()
                }
            }.id("One minute of breathing")
            Section("Grounding") {
                ProgressView("Step \(step+1) of 5",value:Double(step+1),total:5)
                Text(cues[step]).font(.headline)
                Text("Skip any sense that is uncomfortable or unavailable.")
                Button(step == 4 ? "Finish and record" : "Next sense") {
                    if step == 4 {
                        if Vital.save(db,[DailyRecord("Grounding","Five senses",1)],status:&status) { step = 0 }
                    } else { step += 1 }
                }
                Button("Start over") { step = 0 }
            }.id("Grounding")
        }.pageIdentity("VitalPause").navigationTitle("Take a pause")
        .onChange(of:phase) { _,p in if p != .active { running = false } }
        .task(id:running) {
            guard running else { return }
            while second < 60 {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                guard running && phase == .active else { return }
                second += 1
            }
            running = false
            status = "Finished. Return to your normal breathing."
        }
        .onDisappear { running = false }
    }
}

struct VitalHabits: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @Query(sort:\DailyHabit.title) private var habits:[DailyHabit]
    @State private var selected:UUID?
    @State private var price = ""
    @State private var trigger = ""
    @State private var quantity = 1
    @State private var status = ""
    @State private var record = false
    private var habit:DailyHabit? { habits.first { $0.id == selected } }
    private var name:String { habit?.title ?? "Smoking" }
    private var key:String { habit?.id.uuidString ?? "smoking" }
    private var matching:[DailyRecord] {
        rows.filter { $0.category == "Habit cost" && $0.documentTags?.first == key && $0.created >= Vital.start(30) && $0.created <= Date() }
    }
    var body:some View {
        CompassForm {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    Button("Smoking") { selected = nil }
                    ForEach(habits) { item in
                        Button(item.title) { selected = item.id }
                            .accessibilityAddTraits(selected == item.id ? .isSelected : [])
                    }
                }.buttonStyle(.bordered)
            }
            if !status.isEmpty { Text(status) }
            Section("Log a habit or smoking episode") {
                Picker("Activity",selection:$selected) {
                    Text("Smoking").tag(nil as UUID?)
                    ForEach(habits) { item in Text(item.title).tag(Optional(item.id)) }
                }
                Stepper("\(quantity) units or sessions",value:$quantity,in:1...100)
                VitalMoneyField("Total cost for this entry",$price)
                TextField("Trigger or situation",text:$trigger).guideField("Trigger or situation",empty:trigger.isEmpty)
                Toggle("Also post cost as an expense",isOn:$record)
                Text("Smoking also updates the daily session count. Other habits get a check-in for today. Leave expense posting off if the purchase is already in your ledger.").font(.caption)
                Button("Record activity") { save() }.disabled(Vital.clean(trigger).isEmpty)
            }
            review
            NavigationLink("Adjust reduction goals") { HealthCoach() }
            NavigationLink("Update routine rules") { RoutineDesk() }
        }.pageIdentity("VitalHabits").navigationTitle("Habit costs").scrollDismissesKeyboard(.interactively)
    }
    private func save() {
        guard let cents = Vital.amount(price), selected == nil || habit != nil else { status = "Check the cost and activity."; return }
        let cue = Vital.clean(trigger).lowercased()
        let note = name + " · " + cue + " × \(quantity)"
        var entries = [Vital.tagged("Habit cost",note,cents,[key,cue,String(quantity)])]
        if let habit {
            let today = DailyHabit.key(.now)
            if !habit.days.contains(today) { habit.days.append(today) }
        } else { entries.append(DailyRecord("Smoking (sessions)","Trigger · " + cue,quantity)) }
        if record && cents > 0 { entries.append(DailyRecord("Expense",name,cents)) }
        if Vital.save(db,entries,status:&status) { trigger = ""; price = ""; record = false }
    }
    private var review:some View {
        let cost = matching.reduce(0) { $0 + $1.amount }
        let groups = Dictionary(grouping:matching) { row in row.documentTags?.dropFirst().first ?? "Other" }
        let order = groups.keys.sorted { (groups[$0]?.count ?? 0) > (groups[$1]?.count ?? 0) }
        let hour = Dictionary(grouping:matching) { Calendar.current.component(.hour,from:$0.created) }.max { $0.value.count < $1.value.count }?.key
        return Section(name + " · 30 days") {
            LabeledContent("Recorded here",value:Vital.usd(cost))
            LabeledContent("At this pace per year",value:Vital.usd(cost*365/30))
            Text("Estimate assumes the last 30 days are representative. Unlogged days count as zero.").font(.caption)
            ForEach(order,id:\.self) { cue in
                let group = groups[cue] ?? []
                LabeledContent(cue + " · \(group.count) entries",value:Vital.usd(group.reduce(0) { $0 + $1.amount }))
            }
            if let cue = order.first, let hour {
                let action = habit == nil ? "Pause and try grounding instead" : "Prepare for " + name
                Text("Most common trigger · \(cue). Busiest hour · \(hour):00. Try a check-in ten minutes before that hour.")
                Button("Add next check-in task") {
                    let cal = Calendar.current
                    let when = cal.nextDate(after:Date(),matching:DateComponents(hour:(hour+23)%24,minute:50),matchingPolicy:.nextTime) ?? Date()
                    db.insert(CompassTask(title:action,dueDate:when))
                    _ = Vital.save(db,status:&status)
                }
            }
        }
    }
}
