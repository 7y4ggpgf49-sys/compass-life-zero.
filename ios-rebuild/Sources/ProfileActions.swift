import SwiftUI
import SwiftData

struct ProfileActions: View {
    let prompts: [String]
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var notes: [CompassMemory]

    var body: some View {
        CompassList {
            if !prompts.isEmpty {
                let answered = prompts.filter { prompt in notes.contains { $0.title == prompt } }.count
                ProgressView(value:Double(answered),total:Double(prompts.count)) {
                    Text("\(answered) of \(prompts.count) profile questions answered")
                }.padding().compassCard()
            }
            Text("Choose a saved answer and review its use. Each action is separate. Editing or deleting the original memory later leaves applied changes intact.")
            ForEach(prompts.indices, id: \.self) { index in
                if let note = notes.first(where: { $0.title == prompts[index] }) {
                    NavigationLink {
                        ProfileApplication(answer: note.content, index: index)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(note.title).bold()
                            Text(note.content).lineLimit(2).font(.caption)
                        }
                    }
                }
            }
            NavigationLink("Review memory privacy") { MemoryAccess() }
        }.pageIdentity("ProfileActions").navigationTitle("Apply your answers")
    }
}

private struct ProfileApplication: View {
    enum Destination: String, CaseIterable {
        case home = "Home sections", task = "Planner task", goal = "Measurable goal"
        case habit = "Weekly habit", project = "Project checklist", routine = "Paused routine"
        case budget = "Monthly spending limit", health = "Daily wellness target"
        case voice = "Friday voice", privacy = "Private assistant mode", draft = "Studio draft"
    }
    let answer: String
    @Environment(\.modelContext) private var db
    @State private var destination: Destination
    @State private var title: String
    @State private var detail = ""
    @State private var amount = ""
    @State private var date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var days = 5
    @State private var repeatDays = 0
    @State private var metric = 0
    @State private var pitch = 0.94
    @State private var speed = 1.0
    @State private var focus = true
    @State private var direction = true
    @State private var totals = true
    @State private var shortcuts = true
    @State private var status = ""
    @State private var reviewing = false
    private let metrics = ["Water (oz)", "Protein (g)", "Training (min)", "Calories", "Sleep (min)"]
    private let keys = ["daily.water", "daily.protein", "daily.training", "daily.energy", "daily.sleep"]
    private let maxima = [500,500,720,12000,1440]

    init(answer: String, index: Int) {
        self.answer = answer
        let defaults: [Destination] = [.home,.task,.draft,.task,.budget,.goal,.health,.habit,.goal,.project,.task,.routine,.voice,.privacy]
        _destination = State(initialValue: defaults.indices.contains(index) ? defaults[index] : .task)
        _title = State(initialValue: String(answer.prefix(140)))
        let store = UserDefaults.standard
        _pitch = State(initialValue: store.object(forKey: "compass.friday.pitch") as? Double ?? 0.94)
        _speed = State(initialValue: store.object(forKey: "compass.friday.speed") as? Double ?? 1.0)
        _focus = State(initialValue: store.object(forKey: "home.focus") as? Bool ?? true)
        _direction = State(initialValue: store.object(forKey: "home.direction") as? Bool ?? true)
        _totals = State(initialValue: store.object(forKey: "home.totals") as? Bool ?? true)
        _shortcuts = State(initialValue: store.object(forKey: "home.shortcuts") as? Bool ?? true)
    }

    var body: some View {
        CompassForm {
            HStack {
                Label("Saved answer",systemImage:"person.crop.circle")
                Image(systemName:"arrow.right")
                Text(destination.rawValue).bold()
            }.padding().compassCard().fridayLens()
            Section("Saved answer") { Text(answer).textSelection(.enabled) }
            Section("Choose a destination") {
                Picker("Use for",selection:$destination) {
                    ForEach(Destination.allCases,id:\.self) { Text($0.rawValue) }
                }.onChange(of:destination) { _,_ in status = ""; amount = ""; detail = "" }
                controls
            }
            Section {
                Button("Review change") { reviewing = true }
                if !status.isEmpty { Text(status) }
            } footer: {
                Text("Settings replace values on this device. Tasks and goals can sync if you use encrypted sync. No AI request or external action is made.")
            }
        }.pageIdentity("ProfileApplication").navigationTitle("Personalize")
        .confirmationDialog("Apply " + destination.rawValue + "?",isPresented:$reviewing,titleVisibility:.visible) {
            Button("Apply to Compass") { apply() }
        } message: { Text("Use the values shown in this form. Your saved profile answer stays unchanged.") }
    }

    @ViewBuilder private var controls: some View {
        switch destination {
        case .home:
            Toggle("Focus",isOn:$focus)
            Toggle("Direction",isOn:$direction)
            Toggle("Totals",isOn:$totals)
            Toggle("Shortcuts",isOn:$shortcuts)
        case .privacy:
            Text("Turn on Local commands only. Turn off chat archiving and continuous listening. Revoke every AI memory grant. Saved chats and cloud records remain.")
        case .voice:
            Text(String(format:"Pitch %.2f • speed %.2f×",pitch,speed))
            Slider(value:$pitch,in:0.8...1.2,step:0.01) { Text("Pitch") }
            Slider(value:$speed,in:0.7...1.3,step:0.05) { Text("Speed") }
        case .budget:
            TextField("Monthly USD limit",text:$amount).guideField("Monthly USD limit",empty:amount.isEmpty).keyboardType(.decimalPad)
        case .health:
            Picker("Measure",selection:$metric) {
                ForEach(metrics.indices,id:\.self) { index in Text(metrics[index]).tag(index) }
            }.onChange(of:metric) { _,_ in amount = "" }
            TextField("Your chosen daily target",text:$amount).guideField("Your chosen daily target",empty:amount.isEmpty).keyboardType(.numberPad)
            Text("Enter a whole number up to \(maxima[metric]). Zero disables this target.").font(.caption)
        case .draft:
            Text("Copy this answer into an editable Studio draft.")
        default:
            TextField("Short title",text:$title,axis:.vertical)
            if destination == .habit {
                Stepper("\(days) days per week",value:$days,in:1...7)
            } else {
                DatePicker("When",selection:$date,in:Date.now...)
            }
            if destination == .task || destination == .routine {
                Picker("Repeat",selection:$repeatDays) {
                    Text("Once").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                }
            }
            if destination == .goal {
                TextField("Target number",text:$amount).guideField("Target number",empty:amount.isEmpty).keyboardType(.numberPad)
                TextField("Unit",text:$detail).guideField("Unit",empty:detail.isEmpty)
            }
            if destination == .project || destination == .routine {
                TextField("One step per line",text:$detail,axis:.vertical).lineLimit(3...12)
            }
        }
    }

    private func apply() {
        let store = UserDefaults.standard
        let transaction = ModelContext(db.container)
        transaction.autosaveEnabled = false
        let label = title.trimmingCharacters(in:.whitespacesAndNewlines)
        let clean = detail.trimmingCharacters(in:.whitespacesAndNewlines)
        let steps = clean.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
        if [Destination.task,.habit,.project,.routine,.goal].contains(destination), !(1...140).contains(label.count) {
            status = "Enter a title up to 140 characters."; return
        }
        if [Destination.routine,.project].contains(destination) && (!(1...12).contains(steps.count) || Set(steps).count != steps.count) {
            status = "Enter 1 to 12 distinct steps."; return
        }
        let duplicate = VaultProblem("A matching record already exists. Edit it in its workspace.")
        do {
            switch destination {
            case .home:
                store.set(focus,forKey:"home.focus")
                store.set(direction,forKey:"home.direction")
                store.set(totals,forKey:"home.totals")
                store.set(shortcuts,forKey:"home.shortcuts")
            case .privacy:
                store.set(true,forKey:"compass.assistant.forceLocal")
                store.set(false,forKey:"friday.archive")
                store.set(false,forKey:"compass.friday.repeat")
                store.set(Data(),forKey:"friday.grants.v1")
            case .voice:
                store.set(speed,forKey:"compass.friday.speed")
                store.set(pitch,forKey:"compass.friday.pitch")
            case .budget:
                guard let cents = BudgetMonth.limitCents(amount) else { status = "Enter a positive USD amount up to 10 million."; return }
                store.set(cents,forKey:"compass.monthlyBudgetCents")
            case .health:
                guard let target = Int(amount), (0...maxima[metric]).contains(target) else { status = "Check the target range."; return }
                store.set(target,forKey:keys[metric])
            case .draft:
                if try transaction.fetch(FetchDescriptor<DailyRecord>()).contains(where:{ $0.category == "Draft" && $0.note == answer }) { throw duplicate }
                transaction.insert(DailyRecord("Draft",answer,0))
            case .task:
                if try transaction.fetch(FetchDescriptor<CompassTask>()).contains(where:{ !$0.isComplete && $0.title == label }) { throw duplicate }
                let task = CompassTask(title:label,dueDate:date)
                transaction.insert(task)
                transaction.insert(TaskPlan(taskID:task.id,repeatDays:repeatDays))
            case .goal:
                guard let target = Int(amount), (1...1_000_000_000).contains(target), !clean.isEmpty else {
                    status = "Enter a positive whole number and a unit."; return
                }
                if try transaction.fetch(FetchDescriptor<CompassGoal>()).contains(where:{ $0.title == label }) { throw duplicate }
                let goal = CompassGoal(title:label)
                transaction.insert(goal)
                transaction.insert(GoalMetric(goalID:goal.id,target:target,achieved:0,unit:clean,deadline:date))
            case .habit:
                if try transaction.fetch(FetchDescriptor<DailyHabit>()).contains(where:{ $0.title == label }) { throw duplicate }
                transaction.insert(DailyHabit(title:label,target:days))
            case .project:
                if try transaction.fetch(FetchDescriptor<CompassProject>()).contains(where:{ $0.title == label }) { throw duplicate }
                let project = CompassProject(title:label,shoot:false,scheduled:date)
                project.steps = steps
                transaction.insert(project)
            case .routine:
                if try transaction.fetch(FetchDescriptor<CompassRoutine>()).contains(where:{ $0.title == label }) { throw duplicate }
                let routine = CompassRoutine(title:label,steps:steps,next:date,interval:repeatDays)
                routine.paused = true
                transaction.insert(routine)
            }
            if transaction.hasChanges { try transaction.save() }
            status = destination == .routine ? "Saved paused. Resume in Routines when ready." : "Applied • " + destination.rawValue
        } catch { status = error.localizedDescription }
    }
}
