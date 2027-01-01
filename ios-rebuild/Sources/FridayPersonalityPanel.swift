import SwiftUI

struct FridayPersonalityPanel: View {
    @AppStorage("friday.style.tone") private var tone = "natural"
    @AppStorage("friday.style.wit") private var wit = 1
    @AppStorage("friday.style.curious") private var curious = true
    @AppStorage("friday.style.sarcasm") private var sarcasm = 1
    @AppStorage("friday.style.enthusiasm") private var enthusiasm = 1
    @AppStorage("friday.style.formality") private var formality = 1
    @AppStorage("friday.style.irish") private var irish = true
    @AppStorage("friday.style.destination") private var destination = ""
    @AppStorage("compass.backend.url") private var origin = ""
    @AppStorage("friday.initiative.enabled") private var enabled = true
    @AppStorage("friday.initiative.calendar") private var calendar = false
    @AppStorage("friday.initiative.casual") private var casual = true
    @AppStorage("friday.initiative.recommend") private var recommend = 0
    @AppStorage("friday.initiative.setup") private var setup = true
    @AppStorage("friday.initiative.tasks") private var tasks = true
    @AppStorage("friday.initiative.reminders") private var reminders = true
    @AppStorage("friday.initiative.goals") private var goals = false
    @AppStorage("friday.initiative.memory") private var memory = false
    @AppStorage("friday.initiative.name") private var useName = false
    @AppStorage("friday.initiative.details") private var details = false
    @AppStorage("friday.initiative.interval") private var interval = 60
    @AppStorage("friday.initiative.limit") private var limit = 3
    @AppStorage("friday.initiative.quiet") private var quiet = true
    @AppStorage("friday.initiative.start") private var start = 1320
    @AppStorage("friday.initiative.end") private var end = 420
    @AppStorage("friday.initiative.pauseUntil") private var pauseUntil = 0.0

    var body: some View {
        Section {
            Picker("Tone",selection:$tone) {
                ForEach(FridayStyle.Tone.allCases,id:\.rawValue) { option in
                    Text(option.label).tag(option.rawValue)
                }
            }
            Picker("Humor",selection:$wit) {
                Text("Off").tag(0)
                Text("Dry").tag(1)
                Text("Playful").tag(2)
            }.disabled(tone == "professional")
            Picker("Sarcasm",selection:$sarcasm) {
                Text("Off").tag(0); Text("Match humor").tag(1); Text("Occasional").tag(2)
            }.disabled(tone == "professional" || wit == 0)
            Picker("Enthusiasm",selection:$enthusiasm) {
                Text("Low").tag(0); Text("Balanced").tag(1); Text("Encouraging").tag(2)
            }.disabled(tone == "professional")
            Picker("Formality",selection:$formality) {
                Text("Relaxed").tag(0); Text("Match tone").tag(1); Text("Formal").tag(2)
            }.disabled(tone == "professional")
            Toggle("Subtle Irish phrasing",isOn:$irish)
            Toggle("Ask useful follow-up questions",isOn:$curious)
            Toggle("Share reply style with this server",isOn:Binding(
                get:{ !origin.isEmpty && destination == origin },
                set:{ destination = $0 ? origin : "" }
            )).disabled(origin.isEmpty)
        } header: { Text("Friday’s writing style") } footer: {
            Text("Applies to Apple Intelligence replies. Serious topics stay professional. Sharing adds only these four preferences to General chats on the connected server. Memory sharing stays separate.")
        }
        Section {
            Toggle("Suggest next steps in Compass",isOn:$enabled)
            Toggle("Task deadlines",isOn:$tasks)
            Toggle("Upcoming reminders",isOn:$reminders)
            Toggle("Goal progress and deadlines",isOn:$goals)
            Toggle("Calendar conflicts and free time",isOn:$calendar)
            if calendar { Text("Uses calendars already authorized for full access. No event titles are spoken.").font(.caption) }
            Toggle("Suggest missing setup",isOn:$setup)
            Toggle("Casual conversation",isOn:$casual)
            Toggle("Match approved memories locally",isOn:$memory)
            if memory {
                NavigationLink("Manage approved memories") { MemoryAccess() }
            }
            Toggle("Use my profile name in spoken greetings",isOn:$useName)
            Toggle("Include titles in suggestions",isOn:$details)
        } header: { Text("Proactive suggestions") } footer: {
            Text("Friday checks selected sources on this device while you use Compass. Suggestions may be spoken. Titles are hidden by default. Memory matches require a current approval and never include note bodies.")
        }
        if enabled {
            Section("Frequency") {
                Picker("Recommendations",selection:$recommend) {
                    Text("Fewer").tag(-1)
                    Text("Balanced").tag(0)
                    Text("More").tag(1)
                }
                Text("Pin or open a suggestion to favor its topic. Dismiss it for fewer similar interruptions.").font(.caption)
                Picker("Minimum gap",selection:$interval) {
                    ForEach(FridayPersonalityPolicy.intervals,id:\.self) { minutes in
                        Text("\(minutes) minutes").tag(minutes)
                    }
                }
                Stepper("Up to \(limit) per day",value:$limit,in:1...12)
            }
        }
        Section {
            Toggle("Quiet hours",isOn:$quiet)
            if quiet {
                DatePicker("From",selection:clock($start),displayedComponents:.hourAndMinute)
                DatePicker("Until",selection:clock($end),displayedComponents:.hourAndMinute)
                if start == end { Text("Matching times silence Friday all day.").foregroundStyle(.secondary) }
            }
            if pauseUntil > Date().timeIntervalSince1970 {
                Button("End pause") { pauseUntil = 0 }
            } else {
                Button("Pause Friday for one hour") { pauseUntil = Date().addingTimeInterval(3600).timeIntervalSince1970 }
            }
        } header: { Text("Unprompted activity") } footer: {
            Text("Compass focus sessions and alert quiet hours also silence suggestions. You can still ask Friday directly.")
        }
    }

    private func clock(_ value:Binding<Int>) -> Binding<Date> {
        Binding(get:{
            let minutes = min(1439,max(0,value.wrappedValue))
            return Calendar.current.date(bySettingHour:minutes/60,minute:minutes%60,second:0,of:Date()) ?? Date()
        },set:{ time in
            let calendar = Calendar.current
            value.wrappedValue = calendar.component(.hour,from:time)*60 + calendar.component(.minute,from:time)
        })
    }
}
