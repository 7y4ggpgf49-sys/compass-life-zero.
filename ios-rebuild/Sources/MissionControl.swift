import SwiftUI
import SwiftData
import Charts

struct MissionHost:ViewModifier {
    @ObservedObject private var engine = MissionEngine.shared
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var api:CompassBackend

    private func activate() {
        guard phase == .active,!ProcessInfo.processInfo.arguments.contains("-FridayCheck") else { return }
        Task { await engine.tick(db.container) }
    }
    func body(content:Content) -> some View {
        content.onAppear { activate() }
            .onChange(of:phase) { _,v in if v == .active { activate() } else { engine.inactive() } }
            .onChange(of:api.connectionID) { _,_ in engine.haltAI() }
            .onChange(of:engine.book.marker) { _,_ in engine.schedule(db.container);if engine.needsRefresh { RoutineRefresh.schedule() } }
            .orbitSheet(isPresented:$engine.opening) {
                NavigationStack {
                    AgentDesk().toolbar { ToolbarItem(placement:.confirmationAction) { Button("Close") { engine.opening = false } } }
                }
            }
    }
}

extension MissionEngine {
    func route(_ input:String) -> String? {
        let key = input.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        let prefix = ["create mission ","assemble a team for ","assign a mission "].first(where:{key.hasPrefix($0)})
        guard prefix != nil || key.hasPrefix("create agent ") || key.hasPrefix("open agent ") || ["open agents","open mission control","mission status","mission reports","pause all missions","stop all agents"].contains(key) else { return nil }
        load()
        guard loaded else { return notice }
        if key == "pause all missions" || key == "stop all agents" {
            stopAll(true)
            return book.stop ? "New Mission Control work stopped. Check independent server schedules separately." : notice
        }
        if key == "mission status" { return summary }
        selection = "";draft = "";specialistDraft = nil
        if key.hasPrefix("create agent ") {
            do {
                specialistDraft = try book.draftSpecialist(String(input.trimmingCharacters(in:.whitespacesAndNewlines).dropFirst(13)))
                presentingReports = false;opening = true
                return "Review this proposed AI specialist in Agent Studio. Saved copies start disabled."
            } catch { return error.localizedDescription }
        }
        presentingReports = key == "mission reports"
        if key.hasPrefix("open agent ") {
            let name = String(key.dropFirst(11))
            let matches = book.roles.filter{$0.id == name || $0.name.lowercased() == name}
            guard matches.count == 1,let agent = matches.first else { return "Use the agent’s exact name in the directory." }
            selection = agent.id
        }
        if let prefix { draft = String(input.trimmingCharacters(in:.whitespacesAndNewlines).dropFirst(prefix.count).prefix(500)) }
        opening = true
        return prefix == nil ? "Mission Control is available for review." : "Review Friday’s proposed team and authorize each local read before execution."
    }
    var summary:String {
        let done = book.jobs.filter{$0.state == .completed}.count
        let open = book.jobs.filter{!$0.terminal}.count
        let waiting = book.jobs.filter{$0.state == .approval}.count
        return "\(open) open • \(waiting) awaiting approval • \(done) verified local reports"
    }
}

struct AgentDesk:View {
    @ObservedObject private var e = MissionEngine.shared
    @Environment(\.modelContext) private var db
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    @AppStorage("mission.view") private var mode = "Adaptive"
    @State private var search = ""
    @State private var division = CrewRole.divisions[0]
    @State private var zoom = 1.0
    @State private var filter = "Active"
    @State private var editor = false
    @State private var agent = false
    @State private var confirm = false
    private var display:String {
        if type.isAccessibilitySize || FridayLivingLayer.conserve || reduce { return "Tactical" }
        return mode == "Adaptive" ? (e.book.jobs.contains{!$0.terminal} ? "Tactical" : "Orbital") : mode
    }
    private var jobs:[CrewJob] {
        e.book.jobs.filter { j in
            guard search.isEmpty || j.objective.localizedCaseInsensitiveContains(search) else { return false }
            switch filter {
            case "Queue":return j.state == .queued
            case "History":return j.terminal
            case "Recovery":return j.state == .paused || j.state == .failed || j.state == .blocked
            case "Approvals":return j.state == .approval
            default:return !j.terminal
            }
        }.sorted { a,b in a.priority == b.priority ? a.due < b.due : a.priority > b.priority }
    }
    var body:some View {
        List {
            Section {
                Text(e.summary).font(.headline)
                if e.reading != nil { ProgressView("Verifying local sources") }
                if !e.notice.isEmpty { Text(e.notice).foregroundStyle(.orange) }
                if !e.loaded { Button("Load protected missions") { e.load() } }
                if e.book.stop {
                    Button("Review and release emergency stop") { confirm = true }
                        .confirmationDialog("Allow new work? Paused missions stay paused.",isPresented:$confirm) { Button("Allow new work") { e.stopAll(false) } }
                } else {
                    Button("Create mission",systemImage:"plus.circle.fill") { editor = true }.disabled(!e.loaded)
                    Button("Emergency stop",systemImage:"stop.circle",role:.destructive) { e.stopAll(true) }
                    Text("Stops new orchestration and requests cancellation of active AI. Already sent requests and separate server schedules cannot be recalled.").font(.caption)
                }
                Picker("Environment",selection:$mode) { ForEach(["Adaptive","Orbital","Tactical","Headquarters"],id:\.self) { Text($0) } }
            }
            if display != "Tactical" { environment }
            Section("Mission desk") {
                Picker("Show",selection:$filter) {
                    ForEach(["Active","Queue","History","Approvals","Recovery"],id:\.self) { Text($0) }
                }
                if jobs.isEmpty { Text("No matching missions. Create one or change the filter.").foregroundStyle(.secondary) }
                ForEach(jobs) { job in
                    NavigationLink { CrewReview(id:job.id) } label: { CrewRow(job:job) }
                }
                Button("Process due local steps") { Task { await e.tick(db.container) } }.disabled(e.book.next(now:.now) == nil)
            }
            Section("Friday supervision") {
                NavigationLink("Agent Directory and Agent Studio") { CrewDirectory() }
                NavigationLink("Collaborative meetings and reports") { CrewReports() }
                NavigationLink("Collective memory") { CrewMemory() }
                NavigationLink("Performance intelligence") { CrewMetrics() }
                NavigationLink("Permissions and resource management") { CrewControls() }
                NavigationLink("Connection health") { ConnectionCommandCenter() }
                NavigationLink("Startup & Verification") { VerificationCenter() }
            }
            Section("Research and existing schedules") {
                NavigationLink("Public research jobs and citations") { ServerResearchDesk() }
                NavigationLink("Specialist reports, AI teams and recovery") { SpecialistDesk() }
                NavigationLink("Manage server schedules") { AutomationControls() }
            }
        }
        .searchable(text:$search,prompt:"Mission objective").navigationTitle("Mission Control")
        .navigationDestination(isPresented:Binding(get:{e.opening && e.specialistDraft != nil},set:{ if !$0 {e.specialistDraft = nil} })) {
            if let proposed = e.specialistDraft { CrewStudio(role:proposed,duplicate:true) }
        }
        .navigationDestination(isPresented:$editor) { CrewComposer(seed:e.draft) }
        .navigationDestination(isPresented:$agent) { CrewProfile(id:e.selection) }
        .navigationDestination(isPresented:$e.presentingReports) { CrewReports() }
        .onAppear {
            e.load()
            if !e.selection.isEmpty && e.opening { agent = true }
            else if !e.draft.isEmpty && e.opening { editor = true }
        }
        .onChange(of:agent) { _,open in if !open { e.selection = "" } }
        .onChange(of:editor) { _,open in if !open { e.draft = "" } }
    }
    private var environment:some View {
        Section {
            Picker("Division",selection:$division) { ForEach(CrewRole.divisions,id:\.self) { Text($0) } }
            let roster = e.book.roles.filter{$0.division == division && !$0.retired}
            if display == "Headquarters" {
                CrewStage()
                ScrollView(.horizontal) {
                    HStack { ForEach(roster) { r in
                        NavigationLink { CrewProfile(id:r.id) } label: {
                            VStack { CrewBadge(role:r); Text(r.name); Text(e.status(r)).font(.caption) }
                        }.padding(8).background(.thinMaterial,in:RoundedRectangle(cornerRadius:18))
                    } }
                }
            } else {
                ScrollView([.horizontal,.vertical]) {
                    CrewOrbit(roles:Array(roster.prefix(8)),edge:284*zoom)
                }.frame(height:300)
                Slider(value:$zoom,in:1...1.8).accessibilityLabel("Network zoom")
                Text("Lines show active team assignments. Open the directory for the full roster.").font(.caption)
            }
        }
    }
}
extension MissionEngine {
    func status(_ r:CrewRole) -> String {
        if r.retired { return "Retired" }
        if let expires = r.expires,expires <= Date() { return "Expired" }
        if !book.enabled(r) { return "Suspended" }
        if activeAI == r.id { return "Analyzing" }
        if let j = book.jobs.first(where:{!$0.terminal && $0.team.contains(r.id)}) {
            if j.state == .queued && j.dependency != nil && !book.ready(j,now:.distantFuture) { return "Awaiting dependency" }
            return j.state.rawValue.capitalized
        }
        return "Standby"
    }
}
struct CrewBadge:View {
    let role:CrewRole
    var body:some View {
        let tint = Color(hue:Double(role.color)/360,saturation:0.68,brightness:0.86)
        Image(systemName:role.symbol).font(.title3).frame(width:44,height:44)
            .background(tint.opacity(0.22),in:Circle()).overlay(Circle().stroke(tint,lineWidth:2)).accessibilityHidden(true)
    }
}
private struct CrewStage:View {
    @EnvironmentObject private var owner:LivingFriday
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body:some View {
        LivingOrb(owner:owner,diameter:172,moving:!reduce,lowPower:FridayLivingLayer.conserve,stage:true)
            .frame(maxWidth:.infinity).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:24))
    }
}
private struct CrewOrbit:View {
    let roles:[CrewRole],edge:CGFloat
    @ObservedObject private var engine = MissionEngine.shared
    @EnvironmentObject private var owner:LivingFriday
    private func point(_ i:Int) -> CGPoint {
        let a = 2*Double.pi*Double(i)/Double(max(1,roles.count))
        return CGPoint(x:edge*(0.5+0.38*cos(a)),y:edge*(0.5+0.38*sin(a)))
    }
    var body:some View {
        ZStack {
            LivingOrb(owner:owner,diameter:84,moving:true,lowPower:false,stage:true)
            ForEach(Array(roles.enumerated()),id:\.element.id) { i,r in
                let status = engine.status(r)
                if !["Retired","Suspended","Standby","Expired"].contains(status) {
                    Path { p in p.move(to:CGPoint(x:edge/2,y:edge/2));p.addLine(to:point(i)) }
                        .stroke(Color.secondary.opacity(0.55),style:StrokeStyle(lineWidth:1,dash:[4,5])).allowsHitTesting(false)
                }
                NavigationLink { CrewProfile(id:r.id) } label: {
                    VStack(spacing:2) { CrewBadge(role:r); Text(r.name).font(.caption2).lineLimit(1) }.frame(width:78)
                }.buttonStyle(.plain).accessibilityLabel(r.name+", "+status).position(point(i))
            }
        }.frame(width:edge,height:edge)
    }
}
struct CrewRow:View {
    let job:CrewJob
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Text(verbatim:job.objective).font(.headline)
            Text("P\(job.priority) • "+job.state.rawValue.capitalized+" • "+job.due.formatted()).font(.caption)
            ProgressView(value:Double(job.findings.count),total:Double(max(1,job.team.count)))
            Text("\(job.findings.count) of \(job.team.count) local readbacks").font(.caption)
        }
    }
}
struct CrewComposer:View {
    var seed = ""
    var member:String?
    var previous:CrewJob?
    @ObservedObject private var e = MissionEngine.shared
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var warning = ""
    @State private var team = [String]()
    @State private var choices = [String:CrewTool]()
    @State private var priority = 1
    @State private var interval = 0
    @State private var due = Date()
    @State private var deadline = Date().addingTimeInterval(86400)
    @State private var limited = false
    @State private var dependency:UUID?
    @State private var ready = false
    private func assign(_ ids:[String]) {
        team = ids
        for id in ids { choices[id] = e.book.role(id)?.tools.first }
    }
    private func save() {
        var job = CrewJob(objective:title.trimmingCharacters(in:.whitespacesAndNewlines),team:team,tools:team.compactMap{choices[$0]})
        job.priority = priority;job.due = due;job.interval = interval;job.deadline = limited ? deadline : nil;job.dependency = dependency
        let saved = e.change { b in
            if let previous,!previous.terminal,let i = b.jobs.firstIndex(where:{$0.id == previous.id}) {
                guard b.jobs[i] == previous,previous.findings.isEmpty else { throw CrewFault.changed }
                job.id = previous.id;job.notes = previous.notes;job.log = previous.log
                try b.validate(job);job.mark(.approval,"Scope revised",at:.now)
                b.jobs[i] = job
            } else { try b.enqueue(job,now:.now) }
        }
        if saved { dismiss() }
    }
    var body:some View {
        Form {
            if team.isEmpty && title.isEmpty {
                Menu("Start from a Friday briefing") {
                    ForEach(TeamBriefing.allCases,id:\.rawValue) { briefing in
                        Button(briefing.rawValue) {
                            let missing = briefing.missing(in:e.book)
                            guard missing.isEmpty else {
                                warning = "Unavailable. Review the following local permissions in Agent Studio. "+missing.joined(separator:", ")
                                return
                            }
                            warning = ""
                            title = briefing.rawValue
                            team = briefing.steps.map{$0.0}
                            choices = Dictionary(uniqueKeysWithValues:briefing.steps)
                        }
                    }
                }
                if !warning.isEmpty { Text(warning) }
            }
            TextField("Objective",text:$title,axis:.vertical)
            CrewDictation(text:$title)
            Button("Suggest a team from the objective") { assign(CrewBook.team(for:title)) }
            Section("Read sequence • up to eight agents") {
                ForEach(team,id:\.self) { id in
                    if let r = e.book.role(id),let first = r.tools.first {
                        Picker(r.name,selection:Binding(get:{choices[id] ?? first},set:{choices[id] = $0})) {
                            ForEach(r.tools,id:\.self) { t in Text(t.rawValue.capitalized) }
                        }
                        Button("Remove "+r.name) { team.removeAll{$0 == id} }
                    }
                }
                Menu("Assign agent") {
                    ForEach(e.book.roles.filter{!team.contains($0.id) && !$0.retired}) { r in Button(r.name) { assignOne(r) } }
                }.disabled(team.count >= 8)
            }
            Section("Schedule") {
                Stepper("Priority \(priority)",value:$priority,in:0...3)
                DatePicker("Earliest run",selection:$due)
                Toggle("Deadline",isOn:$limited)
                if limited { DatePicker("Finish by",selection:$deadline) }
                Picker("Repeat",selection:$interval) {
                    Text("Once").tag(0);Text("Daily").tag(1);Text("Weekly").tag(7);Text("Every 30 days").tag(30)
                }
                Picker("After",selection:$dependency) {
                    Text("No dependency").tag(nil as UUID?)
                    ForEach(e.book.jobs.filter{$0.id != previous?.id && $0.state != .cancelled}) { j in Text(verbatim:j.objective).tag(Optional(j.id)) }
                }
            }
            Text("Completion requires matching local reads for every step. The objective labels the report. No external writes or AI requests. Future runs use current permissions and have no inherited deadline.")
            if !e.notice.isEmpty { Text(e.notice) }
            Button("Save for approval") { save() }.disabled(title.isEmpty || team.isEmpty || e.book.stop)
        }.navigationTitle("Mission briefing").scrollDismissesKeyboard(.interactively)
        .onAppear {
            guard !ready else { return };ready = true
            title = previous?.objective ?? seed
            if let j = previous {
                team = j.team;choices = Dictionary(uniqueKeysWithValues:zip(team,j.tools));priority = j.priority;interval = j.interval
                dependency = j.dependency
                if !j.terminal { due = j.due;deadline = j.deadline ?? deadline;limited = j.deadline != nil }
            } else if let member { assign([member]) } else if !seed.isEmpty { assign(CrewBook.team(for:seed)) }
        }
    }
    private func assignOne(_ role:CrewRole) { team.append(role.id);choices[role.id] = role.tools.first }
}
