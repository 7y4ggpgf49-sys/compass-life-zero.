import SwiftUI
import SwiftData

struct SportCoach: View {
    @Query(sort: \DailyRecord.created, order: .reverse) private var logs: [DailyRecord]
    @State private var distance = 5
    @AppStorage("saved.SportCoach.minutes") private var minutes = 30
    @State private var rounds = 6
    @State private var work = 60
    @State private var rest = 30
    private func clock(_ seconds: Int) -> String { String(format: "%02d:%02d", seconds / 60, seconds % 60) }

    var body: some View {
        CompassForm("SportCoach",["Interval builder", "Session load • latest 12 rated sessions", "Even pace split sheet"]) {
            VStack(alignment:.leading,spacing:8) {
                Text("Session timeline").font(.headline)
                GeometryReader { box in
                    let unit = box.size.width/CGFloat(rounds*work+(rounds-1)*rest)
                    HStack(spacing:0) {
                        ForEach(0..<rounds,id:\.self) { n in
                            Rectangle().fill(.blue).frame(width:CGFloat(work)*unit)
                            if n < rounds-1 { Rectangle().fill(.mint).frame(width:CGFloat(rest)*unit) }
                        }
                    }
                }.frame(height:22).accessibilityHidden(true)
                Text("\(rounds*work) seconds active · \((rounds-1)*rest) seconds resting")
            }.padding().compassCard().fridayLens()
            Section("Interval builder") {
                Stepper("\(rounds) rounds", value: $rounds, in: 2...20)
                Stepper("\(work) seconds active", value: $work, in: 30...300, step: 15)
                Stepper("\(rest) seconds rest", value: $rest, in: 15...180, step: 15)
                let total = rounds * (work + rest) - rest
                Text("Session duration " + clock(total)).foregroundStyle(Atlas.accent)
                let plan = (1...rounds).map { index in
                    let start = (index - 1) * (work + rest)
                    return "Round \(index) • " + clock(start) + " – " + clock(start + work)
                }.joined(separator: "\n")
                Text(plan).monospacedDigit()
                ShareLink(item: plan)
            }.id("Interval builder")
            Section("Session load • latest 12 rated sessions") {
                let rated = logs.filter { $0.category == "Training (min)" && $0.note.hasPrefix("Session effort ") && $0.note.hasSuffix("/10") }
                ForEach(rated.prefix(12)) { row in
                    if let score = Int(row.note.dropFirst("Session effort ".count).dropLast(3)) {
                        let load = Double(score) * Double(row.amount)
                        LabeledContent(row.created.formatted(), value: load.formatted())
                    }
                }
                Text("Minutes × self-rated effort. Compare your recorded sessions only.").font(.caption)
                NavigationLink("Record effort") { TrainingReview() }
            }.id("Session load • latest 12 rated sessions")
            Section("Even pace split sheet") {
                Stepper("\(distance) km", value: $distance, in: 1...42)
                Stepper("\(minutes) minutes", value: $minutes, in: 1...600)
                ForEach(1...distance, id: \.self) { km in
                    LabeledContent("\(km) km", value: clock((minutes * 60 * km + distance / 2) / distance))
                }
            }.id("Even pace split sheet")
        }.pageIdentity("SportCoach").navigationTitle("Sport").tint(Atlas.accent)
    }
}
