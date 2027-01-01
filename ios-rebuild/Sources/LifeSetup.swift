import SwiftUI
import SwiftData

@MainActor enum LifeStorage {
    static var url:URL {
        #if DEBUG && targetEnvironment(simulator)
        if let raw = ProcessInfo.processInfo.environment["LIFE_TEST"],let id = UUID(uuidString:raw) {
            return DeviceEnvelope.file("Fixture-"+id.uuidString)
        }
        #endif
        return DeviceEnvelope.file("LifeSetup-v1")
    }
    static func read() throws -> LifeInterview? { try DeviceEnvelope.load(LifeInterview.self,from:url) }
    static func commit(_ proposal:LifeInterview,expected:UUID?) throws -> LifeInterview {
        guard try read()?.revision == expected else { throw LifeIssue.stale }
        var saved = proposal
        saved.revision = UUID()
        try DeviceEnvelope.save(saved,to:url)
        guard try read()?.revision == saved.revision else { throw LifeIssue.stale }
        return saved
    }
}

struct LifeSetup:View {
    var requestedField:String? = nil
    var onGuidedAnswer:(() -> Void)? = nil
    @State private var offered = false
    @EnvironmentObject private var friday:LivingFriday
    @EnvironmentObject private var voice:CompassVoice
    @EnvironmentObject private var api:CompassBackend
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var db
    @AppStorage("setup.applyDisplayDefaults") private var applyDefaults = false
    @State private var session = LifeInterview()
    @State private var expected:UUID?
    @State private var ready = false
    @State private var interviewing = false
    @State private var answer = ""
    @State private var proposal = [String:String]()
    @State private var estimate = false
    @State private var source = "Typed"
    @State private var notice = ""
    @State private var clarification = ""
    @State private var audio:Task<Void,Never>?
    @State private var audioID = UUID()
    @State private var ai:Task<Void,Never>?
    @State private var removeID:String?
    @State private var publishID:String?
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("compass.assistant.forceLocal") private var local = false
    @FocusState private var focused:Bool
    private var areas:[String] { Set(LifeSchema.fields.map(\.area)).sorted() }
    private var field:LifeField? { session.next }
    private var canSpeak:Bool { !muted && !sleeping && phase == .active }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:18) {
                if !notice.isEmpty { Text(notice).foregroundStyle(.secondary).accessibilityIdentifier("life.status") }
                if !ready { Button("Retry secure storage",action:load) }
                else if interviewing,let field {
                    question(field)
                } else {
                    progress
                    modes
                    NavigationLink("Open Live Editor") { AppearanceStudio() }
                    LifeLayoutReview(session:session,change:save)
                    LifeRecordReview(session:session,change:save)
                    LifeScheduleReview(session:session)
                    LifeNotificationReview(session:session,change:save)
                    review
                    connections
                }
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("LifeSetup").navigationTitle("Friday Life Setup").privacySensitive()
        .toolbar {
            if interviewing { ToolbarItem(placement:.topBarTrailing) { Button("Pause",action:pause) } }
            if focused { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Done") { focused = false } } }
        }
        .onAppear {
            friday.inSetup = true
            if !ready { load() }
            guard ready,!offered,let id = requestedField,LifeSchema.field(id) != nil else { return }
            offered = true
            guard session.applicable(id) else { notice = "Complete its prerequisite first, if applicable."; return }
            guard session.draft.isEmpty || session.draftID == id else { notice = "Finish your saved draft first."; return }
            var edit = session
            edit.editing = id
            begin(edit,voiceMode:false)
            if onGuidedAnswer != nil { focused = true }
        }
        .onDisappear { pause(); friday.interviewActive = false; friday.inSetup = false }
        .onChange(of:friday.interviewKeyboard) { _,_ in
            guard interviewing else { return }
            stop(); proposal = [:]; focused = true
        }
        .onChange(of:friday.interviewVoice) { _,_ in
            guard interviewing,let f = field else { return }
            if audio != nil { stop() }
            else { proposal = [:]; focused = false; listen(f,false) }
        }
        .onChange(of:phase) { _,new in if new != .active { pause() } }
        .onChange(of:canSpeak) { _,allowed in if !allowed { stop() } }
        .confirmationDialog("Remove the setup answer and its undo copy? Applied changes stay in their workspaces.",isPresented:Binding(get:{removeID != nil},set:{if !$0 { removeID = nil }}),presenting:removeID) { id in
            Button("Remove answer",role:.destructive) { var next = session; next.remove(id); _ = save(next) }
        }
        .confirmationDialog("Create a local record? Existing records will never be replaced. Manage the new record in its workspace.",isPresented:Binding(get:{publishID != nil},set:{if !$0 { publishID = nil }}),presenting:publishID) { id in
            Button("Create record") { publish(id) }
        }
    }
    private var progress:some View {
        let fields = LifeSchema.fields.filter(session.included)
        let done = fields.filter{session.answers[$0.id]?.answered == true}
        let missing = fields.filter{session.answers[$0.id]?.answered != true}
        let required = missing.filter(\.required).count
        return VStack(alignment:.leading,spacing:10) {
            Label("Your life in Compass",systemImage:"sparkles").font(.title2.bold())
            if session.next != nil {
                Button { begin(session) } label: {
                    Text("Continue unfinished setup").frame(maxWidth:.infinity,minHeight:44)
                        .contentShape(Rectangle())
                }.compassAction()
            }
            ProgressView(value:Double(done.count),total:Double(max(fields.count,1)))
            Text("\(done.count) of \(fields.count) applicable fields answered")
            Text("\(missing.count) missing · \(required) core · \(missing.count-required) optional").font(.caption)
            Text("Saved on this device. You can include answers in a manual encrypted backup. Estimates never apply automatically.").font(.footnote)
            Toggle("Apply new display preferences when confirmed",isOn:$applyDefaults)
            Text("Only fills unset motion, chart, shortcut, tone, curiosity, roaming and size settings. Restore changes in Live Editor.").font(.caption)
            if session.previous != nil { Button("Undo last interview answer") { var s = session; s.undo(); _ = save(s) } }
            let updates = session.answers.filter{$0.value.answered && session.applicable($0.key)}.sorted{$0.value.date > $1.value.date}.prefix(3)
            ForEach(Array(updates),id:\.key) { item in
                if let f = LifeSchema.field(item.key) { Text("Recent · "+f.area+" · "+item.value.date.formatted()).font(.caption) }
            }
            if !friday.lifeOffer.isEmpty {
                Text("Friday found a possible update. Review it here before saving.")
                Button("Review conversation update") {
                    var s = session; s.editing = friday.lifeOffer.keys.sorted().first
                    begin(s,voiceMode:false)
                    proposal = friday.lifeOffer; source = "Conversation"
                }
                Button("Dismiss suggestion") { friday.lifeOffer = [:] }
            }
        }.padding().compassCard(22,refract:true)
    }
    private var modes:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Start an interview").font(.headline)
            Text("A new mode replaces your place in the interview. Saved answers stay available.").font(.caption)
            ForEach(LifeMode.allCases,id:\.self) { mode in
                if mode == .area {
                    Menu(mode.rawValue) { ForEach(areas,id:\.self) { area in Button(area) { start(mode,area) } } }
                } else { Button(mode.rawValue) { start(mode,"") }.disabled(mode == .voice && !canSpeak) }
            }
        }.buttonStyle(.bordered)
    }
    private var review:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Review by workspace").font(.title3.bold())
            Text("Select any field to correct it or return to a skipped question. Inactive answers are retained until removed.").font(.footnote)
            ForEach(areas,id:\.self) { area in
                let all = LifeSchema.fields.filter{$0.area == area}
                let counts = all.filter(session.included)
                let completed = counts.filter{session.answers[$0.id]?.answered == true}.count
                DisclosureGroup("\(area) · \(completed)/\(counts.count)") {
                    ForEach(all) { item in row(item) }
                }.padding().compassCard()
            }
        }
    }
    private func row(_ f:LifeField) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Button(f.prompt) { var s = session; s.editing = f.id; begin(s,voiceMode:false) }
                .disabled(!session.applicable(f.id))
            if !session.applicable(f.id) { Text("Inactive · dependent on earlier answers").font(.caption) }
            if let a = session.answers[f.id] {
                Text(a.value)
                Text(a.status.rawValue.capitalized + " · " + a.source + " · " + a.date.formatted()).font(.caption)
                if session.outdated(f) { Text("Due for review").foregroundStyle(.secondary) }
                if session.settings[f.id] != nil { Text("Restore or release the change in Live Editor before removing its history.").font(.caption) }
                if a.status == .confirmed && ["goal","fitness","name","memory"].contains(f.id) {
                    Button(["goal","fitness"].contains(f.id) ? "Create goal…" : "Add to profile memory…") { publishID = f.id }
                }
                Button("Remove answer",role:.destructive) { removeID = f.id }.disabled(session.settings[f.id] != nil)
            } else { Text(f.required ? "Core field" : "Optional").font(.caption) }
        }.padding(.vertical,6)
    }
    private var connections:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Connections").font(.headline)
            Text("Optional. Calendar and notifications need iOS permission. Google and bank links need external authorization. Never enter passwords in an interview.")
            NavigationLink("Apple permissions and notifications") { PermissionDesk() }
            NavigationLink("Google mail, calendars and bank") { RememberedAccess() }
            NavigationLink("Compass Cloud") { CloudDesk() }
            NavigationLink("Check live connections") { LiveAccess() }
            #if PERSONAL_BUILD
            Text("Direct HealthKit and the companion app require separate provisioning.")
            #endif
            NavigationLink("Health records and imports") { NativeHealthScreen() }
            NavigationLink("Watch options") { NativeWatchScreen() }
        }.padding().compassCard()
    }
    @ViewBuilder private func question(_ f:LifeField) -> some View {
        VStack(alignment:.leading,spacing:14) {
            Text(f.area).font(.headline).foregroundStyle(.secondary)
            Text(f.prompt).font(.title2.bold()).accessibilityIdentifier("life.question")
            if let prior = session.answers[f.id],prior.answered { Text("Previously · "+prior.value) }
            if proposal.isEmpty {
                entry(f)
            } else {
                ForEach(LifeSchema.fields.filter{proposal[$0.id] != nil}) { item in
                    Text(item.prompt).font(.caption)
                    if let existing = session.answers[item.id],existing.answered,existing.value != proposal[item.id] {
                        Text("Replaces · "+existing.value).foregroundStyle(.secondary)
                    }
                    Text(proposal[item.id] ?? "").bold()
                    if ["bill","occasion"].contains(item.id),session.answers[item.id]?.answered == true,
                       session.answers[item.id]?.value != proposal[item.id] {
                        Text("Changing this answer also resets its linked setup details. Existing workspace records stay unchanged.")
                    }
                }
                if proposal["work"] == "No" || proposal["vehicle"] == "No" {
                    Text("Related details will be inactive. They will not be deleted.")
                }
                Toggle("These values are estimates",isOn:$estimate)
                if applyDefaults,proposal.count == 1,let id = proposal.keys.first,
                   LifeInterview.lowRisk.contains(id),let f = LifeSchema.field(id),
                   LifePreferenceChange.read(f,.standard) == nil,!estimate {
                    Text("Confirming also applies this display setting if it is still unset.").font(.footnote)
                }
                Button("Confirm answers") { confirm() }.compassAction()
                Button("Correct response") { stop(); proposal = [:] }
            }
            if audio != nil { Button("Stop voice") { stop() } }
        }.padding().compassCard(22,refract:true)
    }
    @ViewBuilder private func entry(_ f:LifeField) -> some View {
        Text(f.hint).font(.caption)
        if let known = LifePreferenceChange.read(f,.standard),f.parse(known) != nil {
            Button("Use current setting · "+known) { answer = known; source = "Workspace" }
        }
        if f.id == "name" {
            Button("Use authorized profile name") {
                do {
                    let names = try db.fetch(FetchDescriptor<CompassMemory>()).filter{$0.title == ProfileInterview.name && MemoryPolicy.permitted($0.id)}
                    guard names.count == 1,let name = names.first else { notice = "No unique authorized name. Check Memory permissions."; return }
                    answer = name.content; source = "Profile"
                } catch { notice = error.localizedDescription }
            }
        }
        if case let .choices(choices,many) = f.kind {
            ForEach(choices,id:\.self) { choice in
                let parts = answer.components(separatedBy:", ")
                Button(parts.contains(choice) ? "✓ "+choice : choice) {
                    answer = many ? choices.filter{($0 == choice) != parts.contains($0)}.joined(separator:", ") : choice
                    source = "Selection"
                }.buttonStyle(.bordered)
            }
        }
        TextField("Your answer",text:Binding(get:{answer},set:{answer = String($0.prefix(501));source = "Typed"}),axis:.vertical)
            .textFieldStyle(.roundedBorder).focused($focused).accessibilityIdentifier("life.answer")
            .overlay { if onGuidedAnswer != nil { RoundedRectangle(cornerRadius:8).stroke(Color.accentColor,lineWidth:2).allowsHitTesting(false) } }
        Button("Review answer") { preview(f) }.compassAction().disabled(answer.isEmpty)
        Button("Answer by voice",systemImage:"mic") { listen(f,false) }.disabled(audio != nil)
        if api.isConfigured && !local {
            Button("Ask Friday to explain this field") { explain(f) }.disabled(ai != nil)
            Text("Sends the question and format only to your configured AI. Provider usage may apply.").font(.caption)
        }
        if !clarification.isEmpty { Text(clarification) }
        Button("Skip") { confirm(.skipped) }
        Button("Not applicable") { confirm(.inapplicable) }
        Button("Prefer not to answer") { confirm(.declined) }
    }
    private func load() {
        do {
            let stored = try LifeStorage.read()
            expected = stored?.revision; session = stored ?? LifeInterview()
            ready = true; notice = ""
        } catch { ready = false; notice = "Cannot open your saved interview. Unlock the device and retry." }
    }
    @discardableResult private func save(_ s:LifeInterview) -> Bool {
        do {
            session = try LifeStorage.commit(s,expected:expected)
            expected = session.revision; notice = ""; return true
        } catch { notice = error.localizedDescription; return false }
    }
    private func start(_ mode:LifeMode,_ area:String) {
        var s = session
        s.start(mode,area:area)
        begin(s)
    }
    private func begin(_ s:LifeInterview,voiceMode:Bool = true) {
        stop()
        guard save(s) else { return }
        guard let f = field else { friday.interviewActive = false; interviewing = false; notice = "No more applicable questions in this mode."; return }
        interviewing = true; answer = session.draftID == f.id ? session.draft : ""
        proposal = [:]; estimate = false; clarification = ""; source = "Typed"
        friday.interviewActive = true
        if !sleeping && !muted { friday.say(f.prompt) }
        if voiceMode && session.mode == .voice && session.editing == nil { listen(f,true) }
    }
    private func preview(_ f:LifeField) {
        focused = false
        ai?.cancel(); ai = nil
        let extracted = LifeSchema.extract(answer)
        if !extracted.isEmpty && extracted[f.id] != nil { proposal = extracted }
        else if answer.lowercased().hasPrefix("i work ") && answer.lowercased().contains(" from ") {
            notice = "Check the workdays and hours. Example: I work Monday through Friday from 9 AM to 6 PM and earn $23 an hour."
            return
        }
        else if let parsed = f.parse(answer) { proposal = [f.id:parsed] }
        else { notice = "Please clarify. Use "+f.hint; return }
        notice = ""
    }
    private func confirm(_ status:LifeDisposition? = nil) {
        guard let field else { return }
        stop()
        do {
            var s = session
            let edit = s.editing != nil
            if status != nil && s.answers[field.id]?.answered == true {
                notice = "Your earlier answer was kept. Use Remove answer to forget it."
                s.visited.insert(field.id); s.editing = nil
            } else {
                try s.record(status == nil ? proposal : [field.id:""],status:status ?? (estimate ? .estimate : .confirmed),source:source,approved:true)
            }
            let conversation = source == "Conversation" && !proposal.isEmpty
            if status == nil,proposal.count == 1,let id = proposal.keys.first,
               let setting = LifeSchema.field(id),
               let step = s.stagePreference(id,authorized:applyDefaults && !Stability.safe,in:.standard) {
                // Journal the undo before touching the target preference.
                guard save(s) else { return }
                do { try step.write(setting,to:.standard,reverse:false,approved:true) }
                catch { endInterview(); notice = "Answer recorded. Check Live Editor before retrying this preference."; return }
                s = session
            }
            if edit || s.next == nil {
                guard save(s) else { return }
                endInterview()
                notice = "Saved on this device."
                onGuidedAnswer?()
            } else { begin(s) }
            if conversation { friday.lifeOffer = [:] }
        } catch { notice = error.localizedDescription }
    }
    private func endInterview() {
        if friday.interviewActive && LifeSchema.fields.contains(where:{$0.prompt == friday.text}) {
            friday.dismissRequested = true
        }
        friday.interviewActive = false; interviewing = false; focused = false; proposal = [:]; answer = ""
    }
    private func pause() {
        stop()
        guard interviewing else { return }
        var s = session; s.draftID = field?.id ?? ""; s.draft = answer
        if save(s) { endInterview() }
    }
    private func stop() {
        ai?.cancel(); ai = nil; audioID = UUID()
        if audio != nil { audio?.cancel(); audio = nil; voice.stop() }
    }
    private func listen(_ f:LifeField,_ handsFree:Bool) {
        guard !voice.listening,!voice.speaking,phase == .active else { notice = "Finish the current voice request first."; return }
        let ticket = UUID(); audioID = ticket
        audio = Task { @MainActor in
            defer { if audioID == ticket { audio = nil } }
            do {
                if handsFree {
                    guard canSpeak else { throw LifeIssue.permission }
                    try await voice.speak(f.prompt)
                }
                try Task.checkCancellation()
                let input = try await voice.listenOnce(localOnly:true,allowRecovery:true)
                guard audioID == ticket,!Task.isCancelled else { return }
                source = "Voice"
                switch LifeSchema.voiceCommand(input) {
                case "skip":confirm(.skipped);return
                case "not applicable":confirm(.inapplicable);return
                case "prefer not to answer":confirm(.declined);return
                case "pause":pause();return
                default:answer = input
                }
                preview(f)
                if handsFree,!proposal.isEmpty,canSpeak {
                    let summary = LifeSchema.fields.compactMap{proposal[$0.id]}.joined(separator:", ")
                    try await voice.speak("I heard "+summary+". Say confirm to save, or correct to change it.")
                    try Task.checkCancellation()
                    let reply = try await voice.listenOnce(localOnly:true)
                    guard audioID == ticket,!Task.isCancelled else { return }
                    if LifeSchema.voiceCommand(reply) == "confirm" { confirm() }
                    else { proposal = [:]; notice = "Not saved. Try again or type a correction." }
                }
            } catch { if audioID == ticket { notice = error.localizedDescription } }
        }
    }
    private func explain(_ f:LifeField) {
        ai = Task { @MainActor in
            defer { ai = nil }
            do {
                let message = "Explain this setup question in one short sentence. Ask one clarifying question within the same field. No credentials or actions. "+f.prompt+" Format: "+f.hint
                let response = try await api.ask(message,history:[],recover:true,automaticModel:true)
                guard !Task.isCancelled,field?.id == f.id else { return }
                clarification = String(response.prefix(480))
            } catch { if !Task.isCancelled { notice = "AI unavailable. You can continue offline." } }
        }
    }
    private func publish(_ id:String) {
        guard let a = session.answers[id],a.status == .confirmed,let f = LifeSchema.field(id),session.applicable(id) else { return }
        do {
            guard try LifeStorage.read()?.revision == expected else { throw LifeIssue.stale }
            let context = ModelContext(db.container)
            context.autosaveEnabled = false
            let identifier = UUID()
            let isGoal = ["fitness","goal"].contains(id)
            if isGoal {
                let existing = try context.fetch(FetchDescriptor<CompassGoal>())
                guard !existing.contains(where:{$0.title.localizedCaseInsensitiveCompare(a.value) == .orderedSame}) else { throw LifeIssue.stale }
                context.insert(CompassGoal(id:identifier,title:a.value))
            } else {
                let existing = try context.fetch(FetchDescriptor<CompassMemory>())
                guard !existing.contains(where:{$0.title == f.prompt}) else { notice = "Already recorded. Review the existing entry in Memory."; return }
                context.insert(CompassMemory(id:identifier,title:f.prompt,content:a.value))
            }
            try context.save()
            let readback = ModelContext(db.container)
            let verified:Bool
            if isGoal {
                let rows = try readback.fetch(FetchDescriptor<CompassGoal>(predicate:#Predicate { $0.id == identifier }))
                verified = rows.count == 1 && rows.first?.title == a.value
            } else {
                let rows = try readback.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.id == identifier }))
                verified = rows.count == 1 && rows.first?.title == f.prompt && rows.first?.content == a.value
            }
            notice = verified ? (isGoal ? "Saved to Goals." : "Saved to Memory.") : "Could not verify the save. Check the destination before trying again."
        } catch { notice = error.localizedDescription }
    }
}
