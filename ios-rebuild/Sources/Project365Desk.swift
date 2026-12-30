import SwiftUI
import SwiftData
import Charts

struct Project365Desk:View {
    let start:Date
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @AppStorage("365.goal") private var goal = Project365Plan.Goal.general
    @AppStorage("365.days") private var days = 3
    @AppStorage("365.easy") private var easy = true
    @State private var selected = 0
    @State private var session:Project365Plan.Day?
    @State private var now = Date()
    @Environment(\.scenePhase) private var phase
    private let cal = Calendar.current
    private func offset(_ date:Date) -> Int {
        cal.dateComponents([.day],from:cal.startOfDay(for:start),to:cal.startOfDay(for:date)).day ?? 0
    }
    private var today:Int { min(364,max(0,offset(now))) }
    private var records:[DailyRecord] {
        rows.filter { $0.category == "Project 365 day" && (0...today).contains(offset($0.created)) }
    }
    private func day(_ i:Int) -> Project365Plan.Day {
        Project365Plan.plan(i,start:start,goal:goal,days:days,easy:easy)
    }
    @State private var pending:Project365Plan.Day?
    @State private var draftProblem = true
    private func reloadDraft() {
        do {
            pending = try Project365Session.restore(start:start)
            draftProblem = false
        } catch { pending = nil; draftProblem = true }
    }
    private var summary:String {
        let logs = records.sorted { $0.created < $1.created }
        return (["Project 365 • "+start.formatted(date:.long,time:.omitted)] + logs.map {
            $0.created.formatted(date:.abbreviated,time:.omitted)+"\n"+$0.note
        }).joined(separator:"\n\n")
    }

    var body:some View {
        let history = records
        let completed = Set(history.map { offset($0.created) })
        let streak = Project365Plan.streak(days:completed,through:today)
        let chosen = day(selected)
        CompassForm("Project365Desk",["Your year", "Training minutes • last seven days"]) {
            Section("Your year") {
                ProgressView("Day \(today+1) of 365",value:Double(today+1),total:365)
                LabeledContent("Days logged",value:"\(completed.count) of \(today+1)")
                LabeledContent("Current streak",value:"\(streak.current) days")
                LabeledContent("Best streak",value:"\(streak.best) days")
                let recent = rows.filter { $0.created >= Vital.start(7) && $0.created <= now }
                if recent.contains(where:{ ["Fatigue","Soreness"].contains($0.category) && $0.amount >= 7 }) {
                    Label("High soreness or fatigue logged. Consider recovery instead of training.",systemImage:"moon.zzz")
                }
                if draftProblem {
                    Text("Cannot read the workout draft. Unlock the device and retry. The draft is preserved.")
                    Button("Retry workout recovery") { reloadDraft() }
                }
                if let pending, !completed.contains(pending.index) {
                    Button("Resume unfinished day \(pending.index+1)") { session = pending }
                }
            }.id("Your year")
            DisclosureGroup("Weekly schedule") {
                Picker("Training focus",selection:$goal) {
                    ForEach(Project365Plan.Goal.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Stepper("\(days) workout days each week",value:$days,in:3...5)
                Toggle("Gentle volume",isOn:$easy)
                Text("Every fourth week and the final eight days are lighter. Recovery counts. Your schedule changes previews, never saved sessions. Stop if you feel pain or dizziness.").font(.footnote)
            }
            Section("Week \(selected/7+1) • \(chosen.phase)") {
                HStack {
                    Button("Earlier") { selected = max(0,selected-7) }.disabled(selected < 7)
                    Spacer()
                    Button("Today") { selected = today }
                    Spacer()
                    Button("Later") { selected = min(364,selected+7) }.disabled(selected == 364)
                }.buttonStyle(.borderless)
                ForEach((selected/7*7)..<min(365,selected/7*7+7),id:\.self) { i in
                    let plan = day(i)
                    Button { selected = i } label: {
                        HStack {
                            Image(systemName:completed.contains(i) ? "checkmark.circle.fill" : i == selected ? "circle.inset.filled" : "circle")
                            Text(plan.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())).fridayLens()
                            Spacer()
                            Text(completed.contains(i) ? "Logged" : plan.title).fridayLens()
                        }
                    }
                }
                DatePicker("Jump to date",selection:Binding(get:{ chosen.date },set:{ selected = min(364,max(0,offset($0))) }),
                           in:day(0).date...day(364).date,displayedComponents:.date)
            }
            if let row = history.first(where:{ offset($0.created) == selected }) {
                Section("Day \(selected+1) • Saved") {
                    Text(verbatim:row.note).fridayLens()
                    ShareLink("Share this day",item:row.note)
                }
            } else {
                Section("Day \(selected+1) • \(chosen.title)") {
                    if chosen.rest { Text("Take time off. Optional gentle movement should feel comfortable.") }
                    ForEach(chosen.moves) { move in
                        VStack(alignment:.leading) { Text(move.title); Text(move.prescription).font(.caption) }
                    }
                    Button(selected == today ? "Open session" : "Review session") {
                        if let pending, pending.index == selected { session = pending }
                        else { session = chosen }
                    }.disabled(draftProblem || selected > today || pending.map { $0.index != selected && !completed.contains($0.index) } == true)
                    if let pending, pending.index != selected, !completed.contains(pending.index) {
                        Text("Finish or discard the unfinished session for day \(pending.index+1) first.").font(.footnote)
                    }
                }
            }
            Section("Training minutes • last seven days") {
                Chart((max(0,today-6)...today),id:\.self) { index in
                    let minutes = rows.filter { $0.category == "Training (min)" && offset($0.created) == index }.reduce(0) { $0 + $1.amount }
                    BarMark(x:.value("Day",day(index).date,unit:.day),y:.value("Minutes",minutes))
                        .foregroundStyle(Atlas.accent)
                }.frame(height:140)
                Text("Includes all training logged here and in the daily log.").font(.caption)
                ShareLink("Share year report",item:summary)
                NavigationLink("Recovery ratings") { WellnessHistory() }
                NavigationLink("Review Apple Health XML") { HealthXMLImport() }
                Text("Minutes and effort come from your entries. Avoid logging an activity twice if you imported a daily total.").font(.caption)
            }.id("Training minutes • last seven days")
        }
        .pageIdentity("Project365Desk").navigationTitle("Project 365")
        .onAppear { now = Date(); selected = today; reloadDraft() }
        .onChange(of:phase) { _,state in if state == .active { now = Date(); if session == nil { reloadDraft() } } }
        .orbitSheet(item:$session,onDismiss:{ now = Date(); reloadDraft() }) { routine in
            NavigationStack { Project365Session(start:start,day:routine,expected:pending).studioScope("Workout") }
        }
    }
}

private struct Project365Session:View {
    let start:Date
    @State var day:Project365Plan.Day
    @State var expected:Project365Plan.Day?
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @State private var status = ""
    @State private var restSeconds = 60
    @State private var confirm = false
    @State private var discard = false
    @State private var finished = false

    private static func file(start:Date) -> URL {
        URL.applicationSupportDirectory.appendingPathComponent("Project365-\(Int(start.timeIntervalSince1970)).json")
    }
    static func restore(start:Date) throws -> Project365Plan.Day? {
        let url = file(start:start)
        guard let saved = try DeviceEnvelope.load(Project365Plan.Day.self,from:url,legacy:true) else { return nil }
        guard saved.safeToResume else { throw CocoaError(.fileReadCorruptFile) }
        return saved
    }
    private func checkDraft() throws {
        guard day.safeToResume,try Self.restore(start:start) == expected else { throw LifeIssue.stale }
    }
    private func persist() {
        guard !finished else { return }
        status = ""
        do {
            let location = Self.file(start:start)
            try checkDraft()
            try DeviceEnvelope.save(day,to:location)
            guard try Self.restore(start:start) == day else { throw LifeIssue.stale }
            expected = day
        } catch { status = "Session could not be saved for later. "+error.localizedDescription }
    }
    private func close() {
        do {
            try checkDraft()
            if expected?.index == day.index { try DeviceEnvelope.remove(Self.file(start:start)) }
            finished = true
            dismiss()
        } catch { status = "Could not clear the draft safely. Review saved days before retrying." }
    }

    var body:some View {
        CompassForm {
            if !day.rest {
                let regions = Dictionary(grouping:day.moves,by:\.region)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(regions.keys.sorted(),id:\.self) { region in
                            let items = regions[region] ?? []
                            VStack {
                                Text(region).font(.headline)
                                Text("\(items.count) exercises")
                                Text("\(items.reduce(0) { $0 + $1.completed }) sets done").font(.caption)
                            }.padding(10).compassCard().accessibilityElement(children:.combine)
                        }
                    }
                }
            }
            Section(day.title) {
                Text(day.date.formatted(date:.long,time:.omitted)).fridayLens()
                Toggle("Take a recovery day",isOn:$day.rest)
                if !status.isEmpty { Text(status) }
            }
            if !day.rest {
                Section("Session clock") {
                    TimelineView(.periodic(from:.now,by:1)) { tick in
                        let elapsed = day.elapsed(tick.date)
                        LabeledContent("Elapsed",value:String(format:"%02d:%02d",elapsed/60,elapsed%60)).monospacedDigit()
                        if let end = day.breakEnd {
                            let left = max(0,Int(ceil(end.timeIntervalSince(tick.date))))
                            Text(left > 0 ? "Rest • \(left) seconds left" : "Rest timer complete").fridayLens()
                                .font(.headline).foregroundStyle(Atlas.accent)
                        }
                    }
                    Button(day.timerStart == nil ? "Start or resume" : "Pause") { day.toggleTimer(.now) }
                    Button("Use elapsed minutes") { day.minutes = min(600,max(1,day.elapsed(.now)/60)) }.disabled(day.elapsed(.now)<60)
                    Stepper("Between sets • \(restSeconds) seconds",value:$restSeconds,in:15...300,step:15)
                    ProgressView("Sets • \(day.completed) of \(day.target)",value:Double(day.completed),total:Double(max(1,day.target)))
                }
                ForEach($day.moves) { $move in
                    Section {
                        TextField("Movement",text:$move.title)
                        Stepper("Sets • \(move.sets)",value:$move.sets,in:max(1,move.completed)...20)
                        if move.minutes > 0 {
                            Stepper("Minutes per set • \(move.minutes)",value:$move.minutes,in:1...90)
                        } else {
                            Picker("Group",selection:$move.region) {
                                ForEach(["Legs","Back","Chest","Arms","Shoulders","Core"],id:\.self) { Text($0) }
                            }
                            Stepper("Reps • \(move.reps)",value:$move.reps,in:1...100)
                            Stepper("Load • \(move.load.formatted()) lb",value:$move.load,in:0...1500,step:2.5)
                        }
                        Button("Log set • \(move.completed) of \(move.sets)") {
                            move.completed += 1
                            day.breakEnd = Date.now.addingTimeInterval(Double(restSeconds))
                        }.disabled(move.completed >= move.sets || Vital.clean(move.title).isEmpty)
                        if move.completed > 0 { Button("Undo set") { move.completed -= 1; day.breakEnd = nil } }
                    }
                }.onDelete { day.moves.remove(atOffsets:$0) }
                Section {
                    Button("Add exercise") { day.moves.append(.init(title:"",region:"Core",sets:2,reps:8,minutes:0)) }
                    Button("Add timed activity") { day.moves.append(.init(title:"",region:"Cardio",sets:1,reps:0,minutes:5)) }
                }.disabled(day.moves.count >= 25)
                Section("Confirm actual activity") {
                    Stepper("Minutes • \(day.minutes)",value:$day.minutes,in:1...600)
                    Stepper("Effort • \(day.effort)/10",value:$day.effort,in:1...10)
                    Text("Only completed sets will be recorded. Confirm actual minutes before saving.").font(.footnote)
                }
            }
            Section {
                TextField("How did you feel?",text:$day.note,axis:.vertical)
                Button(day.rest ? "Save recovery" : "Finish and save") { confirm = true }
                    .confirmationDialog(day.rest ? "Record a recovery day? Workout sets and minutes will not count." : "Confirm \(day.minutes) actual minutes, effort \(day.effort)/10 and \(day.completed) sets?",isPresented:$confirm,titleVisibility:.visible) {
                        Button("Save day") { save() }
                    }
                    .disabled(!day.rest && (day.completed == 0 || day.moves.contains { $0.completed > 0 && Vital.clean($0.title).isEmpty }))
                Button("Discard session",role:.destructive) { discard = true }
            }
        }
        .pageIdentity("Project365Session").navigationTitle("Day \(day.index+1)")
        .scrollDismissesKeyboard(.interactively)
        .toolbar { Button("Save for later") { persist(); if status.isEmpty { dismiss() } } }
        .onChange(of:day.rest) { _,rest in
            if rest && day.timerStart != nil { day.toggleTimer(.now) }
            if !rest { day.minutes = max(1,day.minutes) }
        }
        .onChange(of:day) { _,_ in persist() }
        .confirmationDialog("Discard unfinished session?",isPresented:$discard,titleVisibility:.visible) {
            Button("Discard",role:.destructive) { close() }
        }
    }
    private func save() {
        do {
            try checkDraft()
            let store = ModelContext(db.container)
            let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Project 365 day" })
            let entries = try store.fetch(query)
            guard day.date <= Date.now, !entries.contains(where:{ Calendar.current.isDate($0.created,inSameDayAs:day.date) }) else {
                status = "Already logged or future date."; return
            }
            var records = [DailyRecord("Project 365 day",day.report,1)]
            if !day.rest {
                guard day.minutes >= 1 else { status = "Enter your actual minutes."; return }
                records.append(DailyRecord("Training (min)","Session effort \(day.effort)/10",day.minutes))
                for move in day.moves where move.minutes == 0 {
                    for _ in 0..<move.completed {
                        records.append(Vital.tagged("Strength set","\(move.title) · \(move.load) lb × \(move.reps)",move.reps,[move.region]))
                    }
                }
            }
            for row in records { row.created = day.date; store.insert(row) }
            try store.save()
            close()
        } catch { status = error.localizedDescription }
    }
}
