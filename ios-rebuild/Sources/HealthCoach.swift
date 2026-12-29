import SwiftUI
import SwiftData
import Charts

struct HealthCoach: View {
    @Query(sort: \DailyRecord.created, order: .reverse) private var rows: [DailyRecord]
    @AppStorage("daily.water") private var water = 0
    @AppStorage("daily.protein") private var protein = 0
    @AppStorage("daily.energy") private var energy = 0
    @AppStorage("daily.sleep") private var sleep = 0
    @AppStorage("daily.training") private var activity = 0
    @AppStorage("saved.HealthCoach.metric") private var metric = "Water (oz)"
    @AppStorage("saved.HealthCoach.period") private var period = 14
    @State private var selection: Date?
    private let names = ["Water (oz)", "Protein (g)", "Training (min)", "Calories", "Sleep (min)", "Smoking (sessions)", "Mood (1–10)"]
    private var targets: [Int] { [water, protein, activity, energy, sleep, 0, 0] }
    private let colors = [Atlas.accent, Color.indigo, Color.teal]
    private let calendar = Calendar.current

    private var totals: [Int?] {
        let today = Dictionary(grouping: rows.filter { calendar.isDateInToday($0.created) && $0.created <= Date() }, by: \.category)
        return names.map { key in today[key]?.reduce(0) { $0 + $1.amount } }
    }

    var body: some View {
        CompassList("HealthCoach",["Daily log • today", "Coaching and planning"]) {
            Section("Daily log • today") {
                dashboard
                DisclosureGroup("Set personal targets") {
                    Text("Zero leaves the target off. Choose your own goals.").font(.caption)
                    Stepper("Water · \(water) oz", value: $water, in: 0...500, step: 4)
                    Stepper("Protein · \(protein) g", value: $protein, in: 0...500, step: 5)
                    Stepper("Energy · \(energy) kcal", value: $energy, in: 0...12000, step: 50)
                    Stepper("Sleep · \(sleep) min", value: $sleep, in: 0...1440, step: 15)
                    Stepper("Training · \(activity) min", value: $activity, in: 0...720, step: 5)
                }
            }.id("Daily log • today")
            NavigationLink("Wellness history and recovery") { WellnessHistory() }
            Section("Trends") { trends }
            Section("Coaching and planning") {
                NavigationLink("Sport sessions and splits") { SportCoach() }
                NavigationLink("Guided programs") { GuidedPractice() }
                NavigationLink("Import Apple Health XML") { HealthXMLImport() }
                NavigationLink("Meal planning and nutrition") { MealPlanner() }
                NavigationLink("Adaptive workouts and strength") { TrainingReview() }
                NavigationLink("Boxing technique and timer") { BoxingPlan() }
                NavigationLink("Smoking check-ins and targets") { SmokingPlan() }
                NavigationLink("Mood, energy and stress") { MoodEntry() }
                NavigationLink("Sleep and recovery notes") { DailyBook(category: "Health notes") }
                #if !PERSONAL_BUILD
                NavigationLink("Apple Health • separate read-only data") { NativeHealthScreen() }
                #endif
            }.id("Coaching and planning")
        }.pageIdentity("HealthCoach").navigationTitle("Health").tint(Atlas.accent)
    }

    private var dashboard: some View {
        let values = totals
        return HStack(spacing: 16) {
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let target = targets[i]
                    let fraction = target > 0 ? min(1.0, Double(values[i] ?? 0) / Double(target)) : 0.0
                    ZStack {
                        Circle().stroke(colors[i].opacity(0.12), lineWidth: 8)
                        Circle().trim(from: 0, to: CGFloat(max(0, fraction)))
                            .stroke(colors[i], style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }.padding(CGFloat(i * 13 + 5))
                }
                Image(systemName: "waveform.path.ecg").foregroundStyle(Atlas.accent)
            }.frame(width: 112, height: 112).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<3, id: \.self) { i in
                    Button { metric = names[i] } label: {
                        VStack(alignment: .leading) {
                            Text(names[i]).font(.caption)
                            let value = values[i].map { $0.formatted() } ?? "—"
                            Text(value + (targets[i] > 0 ? " / \(targets[i])" : "")).font(.headline.monospacedDigit())
                        }.foregroundStyle(colors[i])
                    }.buttonStyle(.borderless)
                }
            }
        }.padding(.vertical, 10)
    }

    private var trends: some View {
        let now = Date()
        let since = calendar.date(byAdding: .day, value: 1 - period, to: calendar.startOfDay(for: now)) ?? now
        let matches = rows.filter { $0.category == metric && $0.created >= since && $0.created <= now }
        let grouped = Dictionary(grouping: matches) { calendar.startOfDay(for: $0.created) }
        let daily: [Date: Double] = grouped.mapValues { items in
            Double(items.reduce(0) { $0 + $1.amount }) / (metric == "Mood (1–10)" ? Double(items.count) : 1)
        }
        let target = targets[names.firstIndex(of: metric) ?? 0]
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Measure", selection: $metric) { ForEach(names, id: \.self) { Text($0) } }
            Picker("Window", selection: $period) {
                ForEach([7,14,30], id: \.self) { Text("\($0) days").tag($0) }
            }.pickerStyle(.segmented)
            if !daily.isEmpty {
                Chart {
                    ForEach(daily.keys.sorted(), id: \.self) { day in
                        BarMark(x: .value("Date", day, unit: .day), y: .value(metric, daily[day] ?? 0))
                            .foregroundStyle(Atlas.metal).cornerRadius(3)
                    }
                    if target > 0 {
                        RuleMark(y: .value("Target", Double(target))).foregroundStyle(.primary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4,4]))
                    }
                }.chartXScale(domain: since...now).frame(height: 160).chartXSelection(value: $selection)
                if let selection {
                    let day = calendar.startOfDay(for: selection)
                    Text(day.formatted(date: .abbreviated, time: .omitted) + " · " + (daily[day]?.formatted() ?? "No entry"))
                }
            }
            Text("\(daily.count) of \(period) days logged. Mood uses daily averages. Missing days are unknown.").font(.caption)
            if target > 0 { Text("Daily target · \(target)").font(.caption) }
            NavigationLink("Log " + metric) { DailyBook(category: metric) }.id(metric)
        }.onChange(of: metric) { _, _ in selection = nil }
    }
}

private struct MealPlanner: View {
    @Environment(\.modelContext) private var db
    @AppStorage("daily.protein") private var protein = 0
    @AppStorage("daily.energy") private var calories = 0
    @AppStorage("daily.meals") private var meals = 3
    @State private var food = ""
    @State private var grams = ""
    @State private var kcal = ""
    @State private var message = ""

    private func split(_ value: Int, at index: Int) -> String {
        guard value > 0 else { return "—" }
        return String(value / meals + (index < value % meals ? 1 : 0))
    }

    var body: some View {
        CompassForm("MealPlanner",["Daily targets", "Log actual intake"]) {
            Section("Daily targets") {
                Stepper("Protein · \(protein) g", value: $protein, in: 0...500, step: 5)
                Stepper("Energy · \(calories) kcal", value: $calories, in: 0...12000, step: 50)
                Stepper("\(meals) meals", value: $meals, in: 2...6)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(0..<meals,id:\.self) { i in
                            VStack(alignment:.leading,spacing:6) {
                                Text("Meal \(i+1)").font(.headline)
                                Text(split(protein,at:i) + " g protein")
                                Text(split(calories,at:i) + " kcal")
                            }.padding().compassCard().accessibilityElement(children:.combine)
                        }
                    }
                }
                Text("Even split of your own targets. A dash means no target.").font(.footnote)
            }.id("Daily targets")
            Section("Log actual intake") {
                TextField("Meal or snack", text: $food).guideField("Meal or snack",empty:food.isEmpty)
                TextField("Protein grams", text: $grams).guideField("Protein grams",empty:grams.isEmpty).keyboardType(.numberPad)
                TextField("Calories", text: $kcal).guideField("Calories",empty:kcal.isEmpty).keyboardType(.numberPad)
                Button("Save meal") {
                    guard let p = Int(grams), let c = Int(kcal), (0...1000).contains(p), (0...30000).contains(c),
                          !food.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        message = "Enter the meal and both measured amounts in whole units."; return
                    }
                    db.insert(DailyRecord("Protein (g)", food, p))
                    db.insert(DailyRecord("Calories", food, c))
                    do {
                        try db.save()
                        food = ""; grams = ""; kcal = ""; message = "Saved both entries in Daily log."
                    } catch { db.rollback(); message = error.localizedDescription }
                }
                Text(message).font(.footnote)
            }.id("Log actual intake")
        }.pageIdentity("MealPlanner").navigationTitle("Nutrition")
    }
}

private struct SmokingPlan: View {
    @AppStorage("coach.smoke.baseline") private var baseline = 0
    @AppStorage("coach.smoke.target") private var target = 0
    @AppStorage("coach.smoke.weeks") private var weeks = 4
    @Query private var entries: [DailyRecord]

    var body: some View {
        CompassForm("SmokingPlan",["Check-in", "Your weekly reduction plan"]) {
            Section("Check-in") {
                NavigationLink("Record sessions") { DailyBook(category: "Smoking (sessions)") }
                let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? Date()
                let recorded = entries.filter { $0.category == "Smoking (sessions)" && $0.created >= start && $0.created <= Date() }
                if !recorded.isEmpty {
                    let count = recorded.reduce(0) { $0 + $1.amount }
                    Text("\(count) logged in the past seven days")
                    Button("Use logged count as baseline") { baseline = count }.disabled(!(1...500).contains(count))
                }
            }.id("Check-in")
            Section("Your weekly reduction plan") {
                Stepper("Baseline · \(baseline)", value: $baseline, in: 0...500)
                Stepper("Target · \(target)", value: $target, in: 0...500)
                Stepper("\(weeks) weeks", value: $weeks, in: 1...12)
                if baseline > target {
                    ForEach(1...weeks, id: \.self) { week in
                        let change = Double((target - baseline) * week) / Double(weeks)
                        let value = Int((Double(baseline)+change).rounded())
                        ProgressView(value:Double(value),total:Double(max(1,max(baseline,target)))) {
                            Text("Week \(week)")
                        } currentValueLabel: { Text("\(value) sessions") }
                    }
                } else { Text("Set a baseline above the target to model a gradual reduction.") }
                Text("A planning estimate using your inputs. Speak with a clinician for support quitting.").font(.caption)
            }.id("Your weekly reduction plan")
        }.pageIdentity("SmokingPlan").navigationTitle("Smoking")
    }
}

private struct BoxingPlan: View {
    @AppStorage("saved.HealthCoach.minutes") private var minutes = 30
    @State private var focus = "Footwork"
    @State private var began: Date?
    @State private var elapsed = 0
    @Environment(\.scenePhase) private var phase
    private let cues = [
        "Footwork": "Use a balanced stance. Practice stepping, sliding and controlled pivots.",
        "Jab and guard": "Relax the jab, return your hand to guard and reset.",
        "Defense": "Practice controlled slips, blocks and step-backs while shadowboxing.",
        "Combinations": "Practice simple two- and three-punch combinations at a comfortable pace."
    ]
    private var rounds: Int { (minutes - 10) / 3 }
    private var duration: Int { minutes * 60 }
    private func seconds(_ now: Date) -> Int {
        min(duration, elapsed + max(0, Int(now.timeIntervalSince(began ?? now))))
    }
    private func pause() { elapsed = seconds(Date()); began = nil }
    private func prompt(_ seconds: Int) -> String {
        if seconds >= duration { return "Session timer complete" }
        if seconds < 300 { return "Warm up" }
        if seconds >= duration - 300 { return "Cool down" }
        let active = seconds - 300
        if active >= rounds * 180 || active % 180 >= 120 { return "Rest" }
        return "Round \(active / 180 + 1) · \(focus)"
    }
    var body: some View {
        CompassForm {
            Section("Technique") {
                Picker("Focus", selection: $focus) {
                    ForEach(cues.keys.sorted(), id: \.self) { Text($0) }
                }
                Stepper("\(minutes) minutes", value: $minutes, in: 20...60)
                Text(cues[focus] ?? "")
                Text("Warm up for 5 minutes. Complete \(rounds) rounds of two minutes with one minute of rest each. Take \((minutes - 10) % 3) additional rest minutes, then cool down for five minutes.")
                    .font(.footnote)
            }.disabled(began != nil || elapsed > 0)
            Section("Foreground timer") {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    let value = seconds(timeline.date)
                    let remaining = duration - value
                    VStack(alignment: .leading) {
                        Text(prompt(value)).font(.headline).fridayLens()
                        Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                            .font(.system(size: 48, weight: .light, design: .rounded)).monospacedDigit().foregroundStyle(Atlas.metal)
                        ProgressView(value: Double(value), total: Double(duration))
                    }
                }
                if began == nil {
                    Button(elapsed == 0 ? "Start" : "Resume") { began = Date() }.disabled(elapsed >= duration)
                } else { Button("Pause") { pause() } }
                Button("Reset") { began = nil; elapsed = 0 }
                NavigationLink("Log actual training") { TrainingReview() }
            }
        }.pageIdentity("BoxingPlan").navigationTitle("Boxing").tint(Atlas.accent)
        .onDisappear { pause() }
        .onChange(of: phase) { _, newPhase in if newPhase != .active { pause() } }
    }
}
