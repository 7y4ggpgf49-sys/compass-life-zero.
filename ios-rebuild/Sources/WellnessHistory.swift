import SwiftUI
import SwiftData
import Charts

struct WellnessHistory: View {
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @Environment(\.modelContext) private var db
    @State private var day = Date()
    @State private var energy = 5
    @State private var stress = 5
    @State private var weight = ""
    @State private var fatigue = 4
    @State private var soreness = 3
    @State private var quality = 7
    @State private var note = ""
    @State private var message = ""
    @State private var metric = "Sleep (min)"
    @AppStorage("saved.WellnessHistory.length") private var length = 30
    @State private var remove = false
    @State private var trigger = "Stress"
    @AppStorage("health.goal.metric") private var goal = "Training (min)"
    @AppStorage("health.goal.threshold") private var threshold = 20
    @AppStorage("health.goal.days") private var targetDays = 3
    @AppStorage("health.goal.ceiling") private var ceiling = false
    private let cal = Calendar.current
    private let measures = ["Weight (lb)", "Energy", "Stress", "Sleep (min)", "Training (min)", "Protein (g)", "Water (oz)", "Calories", "Smoking (sessions)", "Mood (1–10)", "Fatigue", "Soreness", "Sleep quality"]
    private let ratings = ["Weight (lb)", "Energy", "Stress", "Mood (1–10)", "Fatigue", "Soreness", "Sleep quality"]
    private var imported: [DailyRecord] { records.filter { $0.sourceID?.hasPrefix("apple-health:") == true } }

    private func totals(_ name: String, days: Int, ending: Date) -> [Date: Double] {
        let last = cal.startOfDay(for: ending)
        guard let first = cal.date(byAdding: .day, value: 1 - days, to: last) else { return [:] }
        let rows = records.filter { $0.category == name && $0.created >= first && $0.created <= Date() && cal.startOfDay(for: $0.created) <= last }
        return Dictionary(grouping: rows) { cal.startOfDay(for: $0.created) }.mapValues { group in
            let total = group.reduce(0.0) { $0 + Double($1.amount) / (name == "Weight (lb)" ? 10 : 1) }
            return ratings.contains(name) ? total / Double(group.count) : total
        }
    }

    var body: some View {
        CompassForm("WellnessHistory",["Daily summary", "Privacy • this device"]) {
            if !message.isEmpty { Text(message) }
            Section("Daily summary") {
                DatePicker("Review date", selection: $day, in: ...Date.now, displayedComponents: .date)
                ForEach(measures, id: \.self) { name in
                    let amount = totals(name, days: 1, ending: day).values.first
                    LabeledContent(name, value: amount.map { display($0) } ?? "—")
                }
                Text("Daily averages for ratings, totals for other logs. A dash means no data. Apple Health live reads stay separate.").font(.caption)
            }.id("Daily summary")
            Section("Weight • pounds") {
                TextField("Weight in lb",text:$weight).keyboardType(.decimalPad)
                Button("Record weight for review date") {
                    guard let value = Double(weight.replacingOccurrences(of:",",with:".")),(1...2000).contains(value) else { message = "Enter pounds between 1 and 2,000."; return }
                    let row = DailyRecord("Weight (lb)","Tenths of a pound",Int((value*10).rounded()))
                    row.created = day
                    db.insert(row)
                    save("Weight recorded.")
                    metric = "Weight (lb)"
                }
            }
            recovery
            history
            goals
            smoking
            Section("Privacy • this device") {
                Text("Remove imported XML totals only. Manual entries, Apple Health originals and exported backups remain untouched.")
                Button("Remove \(imported.count) XML entries", role: .destructive) { remove = true }.disabled(imported.isEmpty)
            }.id("Privacy • this device")
        }.pageIdentity("WellnessHistory").navigationTitle("Wellness").tint(Atlas.accent)
        .confirmationDialog("Delete all imported Apple Health totals on this device?", isPresented: $remove, titleVisibility: .visible) {
            Button("Delete imported totals", role: .destructive) {
                for row in imported { db.delete(row) }
                save("Removed imported entries.")
            }
        }
    }

    private var recovery: some View {
        Section("Recovery check-in • now") {
            Stepper("Energy · \(energy)/10",value:$energy,in:0...10)
            Stepper("Stress · \(stress)/10",value:$stress,in:0...10)
            Stepper("Fatigue · \(fatigue)/10", value: $fatigue, in: 0...10)
            Stepper("Soreness · \(soreness)/10", value: $soreness, in: 0...10)
            Stepper("Sleep quality · \(quality)/10", value: $quality, in: 0...10)
            TextField("How did you feel?", text: $note, axis: .vertical)
            Button("Save self-ratings") {
                db.insert(DailyRecord("Energy",note,energy))
                db.insert(DailyRecord("Stress",note,stress))
                db.insert(DailyRecord("Fatigue", note, fatigue))
                db.insert(DailyRecord("Soreness", note, soreness))
                db.insert(DailyRecord("Sleep quality", note, quality))
                save("Recovery check-in saved.")
            }
            let sessions = records.filter { $0.category == "Fatigue" }
            if let last = sessions.first, Date().timeIntervalSince(last.created) < 86400 {
                Text("Latest fatigue rating • \(last.amount)/10")
                if last.amount >= 7 { Text("You reported high fatigue. Consider a lighter day and review your sleep log.") }
            } else { Text("No recent fatigue check-in.") }
            ForEach(sessions.prefix(10)) { row in
                Text(row.created.formatted() + " · " + row.note).font(.caption)
            }
        }
    }

    private func display(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(0...1))) }

    private var history: some View {
        let end = cal.startOfDay(for: day)
        let previous = cal.date(byAdding: .day, value: -length, to: end) ?? end
        let current = totals(metric, days: length, ending: day)
        let earlier = totals(metric, days: length, ending: previous)
        return Section("History ending on review date") {
            Picker("Measure", selection: $metric) { ForEach(measures, id: \.self) { Text($0) } }
            Picker("Days", selection: $length) {
                ForEach([7,14,30,90,365], id: \.self) { Text("\($0)").tag($0) }
            }.pickerStyle(.segmented)
            if !current.isEmpty {
                Chart(current.keys.sorted(), id: \.self) { date in
                    BarMark(x: .value("Date", date, unit: .day), y: .value(metric, current[date] ?? 0)).foregroundStyle(Atlas.metal)
                }.frame(height: 140)
                let mean = current.values.reduce(0, +) / Double(current.count)
                LabeledContent("Mean of \(current.count) logged days", value: display(mean))
                if !earlier.isEmpty {
                    let old = earlier.values.reduce(0, +) / Double(earlier.count)
                    LabeledContent("Previous \(earlier.count) logged days in prior period", value: display(old))
                    LabeledContent("Difference in daily means", value: display(mean - old))
                }
            } else { Text("No recorded days in this window.") }
        }
    }

    private var goals: some View {
        let recent = totals(goal, days: 7, ending: Date())
        let count = recent.values.filter { ceiling ? $0 <= Double(threshold) : $0 >= Double(threshold) }.count
        return Section("Personal weekly goal • through today") {
            Picker("Measure", selection: $goal) { ForEach(measures, id: \.self) { Text($0) } }
                .onChange(of: goal) { _, _ in threshold = 1 }
            Toggle("Use a maximum instead of a minimum", isOn: $ceiling)
            Stepper("Threshold · \(threshold)", value: $threshold, in: 0...12000)
            Stepper("Days per week · \(targetDays)", value: $targetDays, in: 1...7)
            ProgressView("\(count) matching days out of \(recent.count) logged", value: Double(min(targetDays, count)), total: Double(targetDays))
            Text("Missing days never count as successes. Personal goals are not clinical recommendations.").font(.caption)
        }
    }

    private var smoking: some View {
        let start = cal.date(byAdding: .day, value: -29, to: cal.startOfDay(for: Date())) ?? Date()
        let labels = ["Stress", "Social", "After eating", "Habit", "Other"]
        let rows = records.filter { $0.category == "Smoking (sessions)" && $0.created >= start && $0.created <= Date() }
        return Section("Smoking triggers • last 30 days") {
            Picker("Reported trigger", selection: $trigger) { ForEach(labels, id: \.self) { Text($0) } }
            Button("Log one session now") {
                db.insert(DailyRecord("Smoking (sessions)", "Trigger · " + trigger, 1))
                save("Session recorded.")
            }
            ForEach(labels, id: \.self) { label in
                let n = rows.filter { $0.note == "Trigger · " + label }.count
                LabeledContent(label, value: String(n))
            }
            Text("Only check-ins tagged here contribute to trigger counts.").font(.caption)
        }
    }

    private func save(_ notice: String) {
        do { try db.save(); message = notice }
        catch { db.rollback(); message = error.localizedDescription }
    }
}
