import SwiftUI
import SwiftData
import Charts

struct VitalTraining: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @State private var start = Date()
    @State private var date = Date()
    @State private var purpose = ""
    @State private var exercise = ""
    @State private var reps = 8
    @State private var sets = 3
    @State private var weight = 20.0
    @State private var region = "Legs"
    @State private var site = "Left arm"
    @State private var measurement = ""
    @State private var status = ""
    private let regions = ["Legs","Back","Chest","Arms","Shoulders","Core"]
    private let cal = Calendar.current
    private var month:[DailyRecord] { rows.filter { $0.created >= Vital.start(28) && $0.created <= Date() } }
    private var strength:[DailyRecord] { rows.filter { $0.category == "Strength set" && $0.created <= Date() } }
    private var trainingDays:Int { Set(month.filter { $0.category == "Training (min)" }.map { DailyHabit.key($0.created) }).count }
    var body:some View {
        CompassForm {
            if !status.isEmpty { Text(status) }
            project
            strengthLog
            measurements
            recovery
            Section("Performance summary") {
                Text(summary).textSelection(.enabled)
                ShareLink(item:summary) { Label("Share performance report",systemImage:"square.and.arrow.up") }
                NavigationLink("Build a training plan") { TrainingReview() }
                #if !PERSONAL_BUILD
                NavigationLink("Review Apple Watch workouts") { NativeWatchScreen() }
                #endif
            }
        }.pageIdentity("VitalTraining").navigationTitle("Training").scrollDismissesKeyboard(.interactively)
    }
    private var project:some View {
        Section("Project 365") {
            if let first = rows.first(where:{ $0.category == "Project 365 start" }),
               let end = cal.date(byAdding:.day,value:365,to:cal.startOfDay(for:first.created)) {
                let days = Set(rows.filter { $0.category == "Project 365 day" && $0.created >= cal.startOfDay(for:first.created) && $0.created < end && $0.created <= Date() }.map { DailyHabit.key($0.created) })
                Text(first.note).font(.headline).fridayLens()
                NavigationLink("Workout calendar and live session") { Project365Desk(start:first.created) }
                ProgressView("\(days.count) of 365 days checked in",value:Double(days.count),total:365)
                Text("Started " + first.created.formatted(date:.abbreviated,time:.omitted) + ". Recovery days count too.")
                DatePicker("Check-in",selection:$date,in:...Date.now,displayedComponents:.date)
                TextField("Training or rest reflection",text:$purpose).guideField("Training or rest reflection",empty:purpose.isEmpty)
                Button("Record day") {
                    let row = DailyRecord("Project 365 day",purpose,1)
                    row.created = cal.startOfDay(for:date)
                    if Vital.save(db,[row],status:&status) { purpose = "" }
                }.disabled(date < cal.startOfDay(for:first.created) || date >= end || days.contains(DailyHabit.key(date)) || Vital.clean(purpose).isEmpty)
                if Date() >= end {
                    Button("Archive completed year") {
                        first.category = "Past 365 start"
                        for row in rows where row.category == "Project 365 day" { row.category = "Past 365 day" }
                        _ = Vital.save(db,status:&status)
                    }
                }
            } else {
                TextField("Your 365-day intention",text:$purpose).guideField("Your 365-day intention",empty:purpose.isEmpty)
                DatePicker("First day",selection:$start,in:...Date.now,displayedComponents:.date)
                Button("Start Project 365") {
                    let row = DailyRecord("Project 365 start",purpose,0)
                    row.created = cal.startOfDay(for:start)
                    if Vital.save(db,[row],status:&status) { purpose = "" }
                }.disabled(Vital.clean(purpose).isEmpty)
            }
        }
    }
    private var strengthLog:some View {
        Section("Strength records") {
            Picker("Muscle group",selection:$region) { ForEach(regions,id:\.self) { Text($0) } }
            TextField("Movement and variation",text:$exercise).guideField("Movement and variation",empty:exercise.isEmpty)
            Stepper("\(sets) sets",value:$sets,in:1...20)
            Stepper("\(reps) reps",value:$reps,in:1...500)
            Stepper("\(weight.formatted()) lb",value:$weight,in:0...2000,step:2.5)
            Button("Log sets") {
                let name = Vital.clean(exercise)
                let records = (0..<sets).map { _ in Vital.tagged("Strength set","\(name) · \(weight) lb × \(reps)",reps,[region]) }
                _ = Vital.save(db,records,status:&status)
            }.disabled(Vital.clean(exercise).isEmpty)
            DisclosureGroup("Heaviest sets by movement and rep count") {
                ForEach(records,id:\.self) { Text($0) }
            }
            Text("Sets by muscle group · 28 days").font(.headline).fridayLens()
            Chart(regions,id:\.self) { name in
                BarMark(x:.value("Sets",groupCount(name)),y:.value("Group",name)).foregroundStyle(Atlas.accent)
            }.frame(height:205)
            Text(balance)
        }
    }
    private func groupCount(_ name:String) -> Int {
        month.filter { $0.category == "Strength set" && $0.documentTags?.first == name }.count
    }
    private var balance:String {
        let counts = regions.map { groupCount($0) }
        guard let high = counts.max(), high > 0 else { return "Log sets with a muscle group to check balance." }
        let low = regions.filter { groupCount($0)*2 < high }
        return low.isEmpty ? "Every tracked group has at least half the busiest group’s sets." :
            "Groups below half the highest set count · " + low.joined(separator:", ") + ". Review your split with your coach. Set count alone cannot measure strength balance."
    }
    private var records:[String] {
        var best = [String:Double]()
        for row in strength {
            guard let gap = row.note.range(of:" · ",options:.backwards),
                  let pounds = Double(row.note[gap.upperBound...].prefix { $0 != " " }), pounds.isFinite else { continue }
            let key = String(row.note[..<gap.lowerBound]).lowercased() + " × \(row.amount)"
            best[key] = max(best[key] ?? 0,pounds)
        }
        return best.keys.sorted().map { $0 + " · " + Vital.decimal(best[$0] ?? 0) + " lb" }
    }
    private var measurements:some View {
        let history = rows.filter { $0.category == "Circumference (mm)" && $0.note == site }
        return Section("Body measurements") {
            Picker("Site",selection:$site) {
                ForEach(["Left arm","Right arm","Left thigh","Right thigh","Chest","Waist"],id:\.self) { Text($0) }
            }
            TextField("Circumference in cm",text:$measurement).guideField("Circumference in cm",empty:measurement.isEmpty).keyboardType(.decimalPad)
            Button("Log measurement") {
                guard let cm = Double(measurement.replacingOccurrences(of:",",with:".")), (1...300).contains(cm) else { status = "Enter 1–300 cm."; return }
                if Vital.save(db,[DailyRecord("Circumference (mm)",site,Int((cm*10).rounded()))],status:&status) { measurement = "" }
            }
            if let latest = history.first, let oldest = history.last {
                LabeledContent("Latest",value:Vital.decimal(Double(latest.amount)/10) + " cm")
                if history.count > 1 {
                    LabeledContent("Change since first",value:Vital.decimal(Double(latest.amount-oldest.amount)/10) + " cm")
                    Chart(Array(history.reversed())) { row in
                        LineMark(x:.value("Date",row.created),y:.value("cm",Double(row.amount)/10)).foregroundStyle(Atlas.accent)
                    }.frame(height:130)
                }
            }
            Text("Use the same location and conditions. Circumference alone cannot distinguish muscle from other changes.").font(.caption)
        }
    }
    private var recovery:some View {
        let recent = month.filter { $0.created >= Vital.start(7) }
        let tired = recent.first { $0.category == "Fatigue" }?.amount
        let sore = recent.first { $0.category == "Soreness" }?.amount
        return Section("Recovery · past week") {
            LabeledContent("Latest fatigue",value:tired.map { "\($0)/10" } ?? "No rating")
            LabeledContent("Latest soreness",value:sore.map { "\($0)/10" } ?? "No rating")
            if max(tired ?? 0,sore ?? 0) >= 7 { Text("High self-rating recorded. Consider a rest day and check with your coach before hard training.") }
            NavigationLink("Record recovery ratings") { WellnessHistory() }
        }
    }
    private var summary:String {
        let stats = "Training · last 28 days through " + Date.now.formatted(date:.abbreviated,time:.omitted)
        let activity = "\(trainingDays) logged days · \(Vital.total(month,"Training (min)")) minutes · \(month.filter { $0.category == "Strength set" }.count) sets"
        return ([stats,activity,balance,"All-time records"] + records).joined(separator:"\n")
    }
}
