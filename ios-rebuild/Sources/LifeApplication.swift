import SwiftUI

struct LifeLayoutReview:View {
    let session:LifeInterview
    let change:(LifeInterview)->Bool
    @State private var message = ""
    var body:some View {
        DisclosureGroup("Live Editor · preview and apply") {
            Text("These settings are shared across Compass. Apply one at a time. Undo restores the value before that change.").font(.footnote)
            ForEach(LifeSchema.fields.filter{$0.key != nil}) { f in
                if let prior = session.settings[f.id] {
                    Text(f.prompt+" · "+prior.after)
                    Button("Restore "+(prior.before ?? "default")) { restore(f,prior) }
                } else if let a = session.answers[f.id],a.status == .confirmed {
                    let old = LifePreferenceChange.read(f,.standard)
                    Text(f.prompt).font(.headline)
                    Text((old ?? "Default")+" → "+a.value)
                    if old != a.value {
                        Button("Apply to "+f.area) {
                            do {
                                guard LifePreferenceChange.read(f,.standard) == old else { throw LifeIssue.stale }
                                let step = LifePreferenceChange(before:old,after:a.value)
                                var next = session; next.settings[f.id] = step
                                guard change(next) else { return }
                                try step.write(f,to:.standard,reverse:false,approved:true)
                                message = "Applied to "+f.area+"."
                            } catch { message = error.localizedDescription }
                        }
                    }
                }
            }
            if !message.isEmpty { Text(message) }
        }.padding().compassCard()
    }
    private func restore(_ f:LifeField,_ step:LifePreferenceChange) {
        do {
            guard try LifeStorage.read()?.revision == session.revision else { throw LifeIssue.stale }
            try step.write(f,to:.standard,reverse:true,approved:true)
            var next = session; next.settings[f.id] = nil
            if change(next) { message = "Original setting restored." }
        } catch { message = error.localizedDescription }
    }
}

struct LifeFill:View {
    let field:String
    @Binding var target:String
    var date:Binding<Date>? = nil
    @State private var show = false
    @State private var value = ""
    @State private var original = ""
    @State private var originalDate:Date?
    @State private var suggestedDay:Date?
    @State private var includeDate = false
    @State private var issue = ""
    @State private var suggestions = [String]()
    @Environment(\.orbitSession) private var owner
    private var prompt:String { LifeSchema.field(field)?.prompt ?? "What should I put here?" }
    var body:some View {
        Button("Ask Friday to Fill This",systemImage:"sparkles") {
            original = target; originalDate = date?.wrappedValue; value = target
            issue = ""; suggestions = []; suggestedDay = nil; includeDate = false
            do {
                if let s = try LifeStorage.read() {
                    let ids = field == "goal" ? ["goal","fitness"] : [field]
                    for key in ids {
                        if let a = s.answers[key],a.status == .confirmed,s.applicable(key) { suggestions.append(a.value) }
                    }
                    if let day = s.answers[field == "bill" ? "due" : "date"],day.status == .confirmed,
                       date != nil,!suggestions.isEmpty,["bill","occasion"].contains(field) {
                        let fmt = DateFormatter()
                        fmt.locale = Locale(identifier:"en_US_POSIX"); fmt.dateFormat = "yyyy-MM-dd"
                        if let d = fmt.date(from:day.value),let originalDate {
                            let c = Calendar.current
                            suggestedDay = c.date(bySettingHour:c.component(.hour,from:originalDate),minute:c.component(.minute,from:originalDate),second:0,of:d)
                        }
                    }
                }
            } catch { issue = "Saved suggestions unavailable. You can still type." }
            show = true
        }.font(.footnote).buttonStyle(.borderless)
        .orbitSheet(isPresented:$show) {
            NavigationStack {
                Form {
                    Section("Required title") {
                        Text(prompt)
                        Text(original.isEmpty ? "No current value" : "Current · "+original)
                        ForEach(suggestions,id:\.self) { option in Button(option) { value = option } }
                        TextField("Proposed answer",text:$value,axis:.vertical)
                        if let suggestedDay { Toggle("Also set "+suggestedDay.formatted(),isOn:$includeDate) }
                        Text("Only the draft changes. Review other fields, date and time before saving.")
                    }
                    if !issue.isEmpty { Text(issue) }
                    Button("Fill draft") {
                        guard original == target,originalDate == date?.wrappedValue else { issue = LifeIssue.stale.localizedDescription; return }
                        guard let valid = LifeSchema.field(field)?.parse(value) else { issue = LifeIssue.invalid.localizedDescription; return }
                        target = valid
                        if includeDate,let suggestedDay { date?.wrappedValue = suggestedDay }
                        show = false
                    }
                    Button("Cancel",role:.cancel) { show = false }
                }.navigationTitle("Ask Friday").onAppear { owner?.say(prompt) }
            }
        }
    }
}

struct LifeScheduleReview:View {
    let session:LifeInterview
    @State private var message = ""
    @State private var pending:[LifeBlock] = []
    @State private var original:Data?
    var body:some View {
        VStack(alignment:.leading) {
            ForEach([true,false],id:\.self) { work in
                let blocks = LifeBlock.proposed(session,work:work)
                if !blocks.isEmpty {
                    Button(work ? "Review work hours in Planner" : "Review sleep hours in Planner") {
                        original = UserDefaults.standard.data(forKey:PlanningOptions.key)
                        pending = blocks
                    }
                }
            }
            if !pending.isEmpty {
                ForEach(pending,id:\.self) { block in
                    Text(LifeSchema.days[block.day-1]+" "+clock(block.start)+"–"+clock(block.end))
                }
                Text("Adds weekly unavailable hours only. No calendar events will be sent. Remove individual blocks in Adaptive Planner.")
                Button("Add to Adaptive Planner",action:apply)
                Button("Cancel") { pending = [] }
            }
            if !message.isEmpty { Text(message) }
        }.onChange(of:session.revision) { _,_ in pending = [] }
    }
    private func clock(_ time:Int) -> String { String(format:"%02d:%02d",time/60,time%60) }
    private func apply() {
        do {
            let prefs = UserDefaults.standard
            guard try LifeStorage.read()?.revision == session.revision,
                  original == prefs.data(forKey:PlanningOptions.key) else { throw LifeIssue.stale }
            var options = PlanningOptions.load()
            if let original,try JSONDecoder().decode(PlanningOptions.self,from:original) != options { throw LifeIssue.stale }
            let existing = options.reserved.map { LifeBlock(day:$0.weekday,start:$0.start,end:$0.end) }
            let missing = pending.filter{!existing.contains($0)}
            guard !missing.isEmpty else { message = "Already in your planner."; pending = []; return }
            for b in missing {
                guard !existing.contains(where:b.overlaps) else { message = "An existing block overlaps. Review your planner first."; return }
                options.reserved.append(.init(weekday:b.day,start:b.start,end:b.end))
            }
            prefs.set(try JSONEncoder().encode(options),forKey:PlanningOptions.key)
            guard PlanningOptions.load() == options else { throw LifeIssue.stale }
            message = "Added \(missing.count) unavailable blocks."; pending = []
        } catch { message = error.localizedDescription }
    }
}
