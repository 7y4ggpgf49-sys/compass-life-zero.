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
                    Button("Keep current value and release undo") {
                        var copy = session; copy.settings[f.id] = nil; _ = change(copy)
                    }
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
    var amount:Binding<String>? = nil
    var frequency:Binding<String>? = nil
    @State private var draftFacts:LifeDraftFacts?
    @State private var revision:UUID?
    @State private var billAmount = ""
    @State private var billInterval = ""
    @State private var originalAmount = ""
    @State private var originalInterval = ""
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
            originalAmount = amount?.wrappedValue ?? ""; originalInterval = frequency?.wrappedValue ?? ""
            billAmount = originalAmount; billInterval = originalInterval
            original = target; originalDate = date?.wrappedValue; value = target
            issue = ""; suggestions = []; suggestedDay = nil; includeDate = false
            draftFacts = nil; revision = nil
            do {
                if let session = try LifeStorage.read() {
                    revision = session.revision
                    suggestions = LifeDraftFacts.choices(field,in:session)
                    draftFacts = LifeDraftFacts(field,in:session)
                    if value.isEmpty,suggestions.count == 1 { value = suggestions[0] }
                    useRelatedFacts()
                }
            } catch { issue = "Saved suggestions unavailable. You can still type." }
            show = true
        }.font(.footnote).buttonStyle(.borderless)
        .orbitSheet(isPresented:$show) {
            NavigationStack {
                Form {
                    Section(field == "limit" ? "Monthly spending limit" : "Required title") {
                        Text(prompt)
                        Text(original.isEmpty ? "No current value" : "Current · "+original)
                        ForEach(suggestions,id:\.self) { option in Button(option) { value = option; useRelatedFacts() } }
                        TextField("Proposed answer",text:$value,axis:.vertical)
                            .onChange(of:value) { _,_ in
                                if let facts = draftFacts,!facts.matches(value) {
                                    if billAmount == facts.amount { billAmount = originalAmount }
                                    if billInterval == facts.frequency { billInterval = originalInterval }
                                    suggestedDay = nil; includeDate = false
                                }
                            }
                        if amount != nil {
                            Text("Current · "+originalAmount+" USD · "+originalInterval)
                            TextField("Amount in USD",text:$billAmount).keyboardType(.decimalPad)
                            Picker("Frequency",selection:$billInterval) {
                                ForEach(["once","weekly","biweekly","monthly"],id:\.self) { Text($0.capitalized).tag($0) }
                            }
                        }
                        if let suggestedDay { Toggle("Also set "+suggestedDay.formatted(),isOn:$includeDate) }
                        Text("Only the draft changes. Review other fields, date and time before saving.")
                    }
                    if !issue.isEmpty { Text(issue) }
                    Button("Fill draft") {
                        if let revision {
                            do { guard try LifeStorage.read()?.revision == revision else { throw LifeIssue.stale } }
                            catch { issue = "Setup changed or became unavailable. Reopen the draft."; return }
                        }
                        guard original == target,originalDate == date?.wrappedValue else { issue = LifeIssue.stale.localizedDescription; return }
                        guard let valid = LifeSchema.field(field)?.parse(value) else { issue = LifeIssue.invalid.localizedDescription; return }
                        if amount != nil {
                            guard amount?.wrappedValue == originalAmount,frequency?.wrappedValue == originalInterval else { issue = LifeIssue.stale.localizedDescription; return }
                            guard valid.count <= 160,let normalized = LifeSchema.field("cost")?.parse(billAmount),BudgetMonth.limitCents(normalized) != nil else { issue = LifeIssue.invalid.localizedDescription; return }
                            amount?.wrappedValue = normalized; frequency?.wrappedValue = billInterval
                        }
                        if field == "limit" && BudgetMonth.limitCents(valid) == nil { issue = LifeIssue.invalid.localizedDescription; return }
                        target = valid
                        if includeDate,let suggestedDay { date?.wrappedValue = suggestedDay }
                        show = false
                    }
                    Button("Cancel",role:.cancel) { show = false }
                }.navigationTitle("Ask Friday").onAppear { owner?.say(prompt) }
            }
        }
    }
    private func useRelatedFacts() {
        guard let facts = draftFacts,facts.matches(value) else { return }
        if amount != nil {
            if originalAmount.isEmpty,let proposal = facts.amount { billAmount = proposal }
            if original.isEmpty,let interval = facts.frequency { billInterval = interval }
        }
        guard let raw = facts.day,let originalDate else { return }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.isLenient = false
        if let d = fmt.date(from:raw) {
            let c = Calendar.current
            let date = c.date(bySettingHour:c.component(.hour,from:originalDate),minute:c.component(.minute,from:originalDate),second:0,of:d)
            if let date,c.isDate(date,inSameDayAs:d),date >= Date() { suggestedDay = date }
        }
    }

}

struct LifeScheduleReview:View {
    let session:LifeInterview
    @State private var message = ""
    @State private var pending:[LifeBlock] = []
    @State private var original:PlanningOptions?
    @State private var undo = false
    var body:some View {
        VStack(alignment:.leading) {
            ForEach([true,false],id:\.self) { work in
                let blocks = LifeBlock.proposed(session,work:work)
                if !blocks.isEmpty {
                    Button(work ? "Review work hours in Planner" : "Review sleep hours in Planner") {
                        do {
                            original = try PlanningOptions.read()
                            pending = blocks
                            message = ""
                        } catch { message = error.localizedDescription }
                    }
                }
            }
            if !pending.isEmpty {
                ForEach(pending,id:\.self) { block in
                    Text(LifeSchema.days[block.day-1]+" "+clock(block.start)+"–"+clock(block.end))
                }
                Text("Adds weekly unavailable hours only. No calendar events will be sent. Each new import replaces the previous undo option. You can also remove individual blocks in Adaptive Planner.")
                Button("Add to Adaptive Planner",action:apply)
                Button("Cancel") { pending = [] }
            }
            if let receipt = original?.setupReceipt,!receipt.isEmpty {
                Button("Undo last planner import (\(receipt.count) blocks)",role:.destructive) { undo = true }
            }
            if !message.isEmpty { Text(message) }
        }
        .onAppear { original = try? PlanningOptions.read() }
        .onChange(of:session.revision) { _,_ in pending = [] }
        .confirmationDialog("Remove only the unchanged hours added by the last import?",isPresented:$undo) {
            Button("Undo import",role:.destructive) { update(reversing:true) }
        }
    }
    private func clock(_ time:Int) -> String { String(format:"%02d:%02d",time/60,time%60) }
    private func apply() { update(reversing:false) }
    private func update(reversing:Bool) {
        do {
            guard let saved = original,try LifeStorage.read()?.revision == session.revision else { throw LifeIssue.stale }
            var options = saved
            let notice:String
            if reversing {
                try options.undoImport()
                notice = "Removed the last imported hours."
            } else {
                let count = try options.add(pending)
                notice = count > 0 ? "Added \(count) unavailable blocks." : "Already in your planner."
            }
            try options.write(replacing:saved)
            original = options
            message = notice
            pending = []
        } catch { message = error.localizedDescription }
    }
}

struct LifeNotificationReview:View {
    let session:LifeInterview
    let change:(LifeInterview)->Bool
    @ObservedObject private var hub = AlertHub.shared
    @State private var issue = ""
    var body:some View {
        ForEach(["sound","haptics"],id:\.self) { id in
            let actual = (id == "sound" ? hub.archive.prefs.sound : hub.archive.prefs.haptics) ? "Yes" : "No"
            if let saved = session.settings[id] {
                Button("Restore alert "+id+" to "+(saved.before ?? "default")) { apply(id,saved,true) }
                Button("Keep alert "+id+" and release undo") {
                    var next = session; next.settings[id] = nil; _ = change(next)
                }
            } else if let answer = session.answers[id],answer.status == .confirmed,answer.value != actual {
                Button("Apply alert "+id+" · "+actual+" → "+answer.value) {
                    apply(id,LifePreferenceChange(before:actual,after:answer.value),false)
                }
            }
        }
        if !issue.isEmpty { Text(issue).font(.caption) }
    }
    private func apply(_ id:String,_ item:LifePreferenceChange,_ undo:Bool) {
        do {
            guard try LifeStorage.read()?.revision == session.revision else { throw LifeIssue.stale }
            let current = (id == "sound" ? hub.archive.prefs.sound : hub.archive.prefs.haptics) ? "Yes" : "No"
            guard current == (undo ? item.after : item.before) else { throw LifeIssue.stale }
            var next = session
            if !undo { next.settings[id] = item; guard change(next) else { return } }
            let enabled = (undo ? item.before : item.after) == "Yes"
            try hub.applyInterviewSound(enabled,sound:id == "sound")
            if undo { next.settings[id] = nil; _ = change(next) }
            issue = "Preference saved. Delivery depends on iOS permissions and Focus."
        } catch { issue = error.localizedDescription }
    }
}
