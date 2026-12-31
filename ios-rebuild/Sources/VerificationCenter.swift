import SwiftUI
import UIKit
import UserNotifications

enum ReviewMode:String,CaseIterable {
    case essential = "Essential",all = "Complete",initial = "First install",update = "New build",custom = "Workspace",single = "Individual",missing = "Missing setup",failed = "Failed",regression = "Regression",links = "Integrations",auto = "Automatic",speed = "Performance",stress = "Stress",offline = "Offline",recovery = "Recovery",security = "Security",friday = "Friday",watch = "Watch",accessibility = "Accessibility",blocked = "Blocked"
}

extension VerificationItem {
    var adapter:ConnectionAdapter? { ConnectionAdapter.allCases.first { $0.id == id } }
    var setupOnly:Bool { id.hasPrefix("setup.") || id.hasPrefix("life.") }
    var requirement:String {
        if let adapter { return adapter.requirement }
        if id.hasPrefix("life.") { return "Answer only if applicable. Review saved information in Life Setup." }
        if kind == "Apple Watch" || kind == "Widget" { return "Provisioned app and compatible Apple device" }
        if id.hasPrefix("auto.") { return "Run the isolated local diagnostics. No account needed." }
        if let route { return WorkspacePaths.steps[route] ?? "Open the workspace to review prerequisites." }
        return "Check the host screen and its listed dependencies first."
    }
    var steps:String {
        if let adapter { return adapter.test }
        if id.hasPrefix("auto.") { return title }
        if kind == "Integration scenario" {
            return title+". Run only with an isolated authorized account. Compare the last known record and access status before and after. Skip unsupported capabilities. Never make payments or send messages."
        }
        if kind == "Alert observation" {
            return "Schedule a diagnostic alert. Check "+title.lowercased()+" on the intended device. Remove diagnostic alerts afterward."
        }
        if kind == "Endurance" { return "Select "+title+" in Crash and stability. Start the storage test and stop if the device becomes uncomfortable." }
        return instruction
    }
    var outcome:String { adapter?.capabilities ?? expected }
}

@MainActor final class VerificationStore:ObservableObject {
    static let shared = VerificationStore()
    @Published private(set) var items:[VerificationItem] = []
    @Published private(set) var book = VerificationLedger()
    @Published var notice = ""
    @Published var showing = false
    @Published private var guideOpen = false
    @Published private(set) var guideHost:GuidePresenter = .root
    @Published var pendingGuide = [String]()
    private var draftKey:String?
    private var noteWriter:Task<Void,Never>?
    @Published var selectedVerdict:TestVerdict?
    @Published var alphabetical = false
    @Published var loading = false
    @Published var running = Set<String>()
    @Published var saving = false
    @Published var filters = ReviewMode.essential
    @Published var query = ""
    @Published var category = ""
    @Published var workspace = 0
    private var index = [String:VerificationItem]()
    private var writer:Task<Void,Never>?
    private var dirty = false
    private var observations = [String:SetupState]()
    var active:VerificationItem? { book.active.flatMap { index[$0] } }
    nonisolated private static var url:URL {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-FridayCheck") {
            let key = ProcessInfo.processInfo.environment["LIFE_TEST"].flatMap(UUID.init(uuidString:))?.uuidString ?? "Default"
            return DeviceEnvelope.file("VerificationFixture-"+key)
        }
        #endif
        return DeviceEnvelope.file("Verification-v1")
    }
    func start() async {
        guard !loading,items.isEmpty else { return }
        loading = true
        defer { loading = false }
        let info = Bundle.main.infoDictionary
        let version = (info?["CFBundleShortVersionString"] as? String ?? "?")+" ("+(info?["CFBundleVersion"] as? String ?? "?")+")"
        do {
            let extra = VerificationCatalog.supplemental()
            let (rows,saved,changed) = try await Task.detached(priority:.utility) {
                guard let file = Bundle.main.url(forResource:"VerificationInventory",withExtension:"json") else { throw CocoaError(.fileNoSuchFile) }
                let source = try JSONDecoder().decode([VerificationItem].self,from:Data(contentsOf:file))
                let rows = extra+source
                var saved = try DeviceEnvelope.load(VerificationLedger.self,from:Self.url) ?? VerificationLedger()
                let before = saved.changes.count
                try saved.install(rows,build:version)
                return (rows,saved,saved.changes.count != before)
            }.value
            book = saved
            index = Dictionary(uniqueKeysWithValues:rows.map { ($0.id,$0) })
            items = rows
            filters = ReviewMode(rawValue:saved.selection) ?? .essential
            category = saved.kind
            query = saved.search
            workspace = saved.selectedWorkspace ?? 0
            alphabetical = saved.alphabetical ?? false
            selectedVerdict = saved.selectedVerdict
            importProbes(ConnectionEngine.shared.ledger.records)
            if changed { rebuildGuide();persist() }
            refreshSetup()
        } catch { notice = "Checklist unavailable. Existing data was preserved. Unlock and retry." }
    }
    func refreshSetup() {
        do {
            let session = try LifeStorage.read() ?? LifeInterview()
            draftKey = session.draft.isEmpty ? nil : "life."+session.draftID
            var map = [String:SetupState]()
            for field in LifeSchema.fields {
                let id = "life."+field.id
                if !session.applicable(field.id) { map[id] = .exempt }
                else if let answer = session.answers[field.id] {
                    switch answer.status {
                    case .confirmed: map[id] = session.outdated(field) ? .partial : .ready
                    case .estimate: map[id] = .partial
                    case .declined,.inapplicable: map[id] = .exempt
                    case .skipped: map[id] = .required
                    }
                } else { map[id] = .required }
            }
            observations = map
            rebuildGuide()
            objectWillChange.send()
        } catch { notice = "Life Setup could not be read. Check protected storage." }
    }
    func setup(_ item:VerificationItem) -> SetupState {
        observations[item.id] ?? book.setup[item.id] ?? (item.setupOnly || item.kind == "Connection" ? .required : .exempt)
    }
    func saveSetup(_ item:VerificationItem,_ state:SetupState) {
        guard !item.id.hasPrefix("life.") else { return }
        book.setup[item.id] = state
        rebuildGuide()
        if book.verdict(item.id) == .pass { book.record(item.id,.retest,method:"Setup changed") }
        persist()
    }
    func checkpoint() {
        guard !items.isEmpty else { return }
        book.selectedWorkspace = workspace
        book.selectedVerdict = selectedVerdict
        book.alphabetical = alphabetical
        book.selection = filters.rawValue
        book.kind = category
        book.search = String(query.prefix(120))
        persist()
    }
    func persist() {
        guard !items.isEmpty else { return }
        dirty = true
        guard writer == nil else { return }
        saving = true
        writer = Task {
            defer { saving = false; writer = nil }
            while dirty {
                dirty = false
                book.marker = UUID()
                let copy = book
                do {
                    try await Task.detached(priority:.utility) {
                        try DeviceEnvelope.save(copy,to:Self.url)
                        guard try DeviceEnvelope.load(VerificationLedger.self,from:Self.url)?.marker == copy.marker else { throw CocoaError(.fileWriteUnknown) }
                    }.value
                } catch { notice = "Verification changes are in memory only. Retry saving before closing."; return }
            }
        }
    }
    @Published var recoveryBusy = false
    func snapshot(recover:Bool) {
        guard !items.isEmpty,!recoveryBusy,!saving else { return }
        recoveryBusy = true
        let copy = book
        Task {
            defer { recoveryBusy = false }
            do {
                let value = try await Task.detached(priority:.utility) {
                    let file = Self.url.appendingPathExtension("checkpoint")
                    if !recover { try DeviceEnvelope.save(copy,to:file) }
                    guard let result = try DeviceEnvelope.load(VerificationLedger.self,from:file),
                          result.schema == 1,recover || result.marker == copy.marker else { throw CocoaError(.fileReadCorruptFile) }
                    return result
                }.value
                if recover {
                    let count = try book.mergeSnapshot(value)
                    notice = "Recovered \(count) missing results in memory. Check the save indicator before leaving."
                    persist()
                } else { notice = "Local checkpoint verified for "+value.build }
            } catch { notice = "No readable checkpoint. Keep your current records and retry after unlocking." }
        }
    }
    func select(_ item:VerificationItem) { book.active = item.id; checkpoint() }
    func mark(_ item:VerificationItem,_ verdict:TestVerdict,_ note:String,method:String = "User") {
        if verdict == .pass,let restriction = item.humanPassRestriction { notice = restriction; return }
        let device = UIDevice.current
        #if targetEnvironment(simulator)
        let environment = "Simulator"
        #else
        let environment = "Device observation"
        #endif
        let evidence = environment+" • "+device.model+" • "+device.systemVersion+" • thermal "+String(ProcessInfo.processInfo.thermalState.rawValue)
        book.record(item.id,verdict,method:method,evidence:evidence,comment:note)
        persist()
    }
    func probe(_ name:String,_ verdict:TestVerdict,_ detail:String = "") {
        guard index["auto."+name] != nil else { return }
        book.record("auto."+name,verdict,method:"Local diagnostic",evidence:detail)
        persist()
    }
    func observe(_ key:String,_ verdict:TestVerdict,_ detail:String) {
        guard index[key] != nil else { return }
        book.record(key,verdict,method:"Local diagnostic",evidence:detail)
        persist()
    }
    func importProbes(_ events:[ConnectionEvidence]) {
        guard !items.isEmpty else { return }
        var changed = false
        for adapter in ConnectionAdapter.allCases where adapter.probe != nil {
            let key = adapter.id+".probe"
            guard let event = events.last(where:{ $0.adapter == adapter }),event.build == book.build else {
                if book.verdict(key) == .pass {
                    book.record(key,.retest,method:"Connection scope changed"); changed = true
                }
                continue
            }
            guard book.lastProbe?[key] != event.id else { continue }
            let status:TestVerdict = event.passed ? .pass : (event.failed ? .fail : .blocked)
            let code = event.status.map { "Response code "+String($0) } ?? "See connection history"
            book.record(key,status,method:"Connection probe",evidence:code,date:event.when)
            var ids = book.lastProbe ?? [:]
            ids[key] = event.id; book.lastProbe = ids; changed = true
        }
        if changed { rebuildGuide();persist() }
    }
    func next(after item:VerificationItem) -> VerificationItem? {
        let list = results(filters).filter { selectedVerdict == nil || book.verdict($0.id) == selectedVerdict }
        let candidates = alphabetical ? list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : list
        let start = candidates.firstIndex(where:{$0.id == item.id}).map { $0+1 } ?? 0
        return candidates.dropFirst(start).first(where:{$0.id != item.id})
    }
    func results(_ mode:ReviewMode) -> [VerificationItem] {
        let changed = book.changes.last
        let recent = Set((changed?.added ?? [])+(changed?.modified ?? []))
        let search = query.trimmingCharacters(in:.whitespacesAndNewlines)
        return items.filter { item in
            guard (category.isEmpty || category == item.kind), search.isEmpty || item.title.localizedCaseInsensitiveContains(search) || item.id.localizedCaseInsensitiveContains(search) || item.source.localizedCaseInsensitiveContains(search) else { return false }
            switch mode {
            case .essential: return item.kind == "Diagnostic" || item.kind == "Setup path"
            case .all: return true
            case .initial: return item.setupOnly || item.kind == "Connection"
            case .update: return recent.contains(item.id)
            case .custom: return item.route == workspace
            case .single: return book.active == item.id
            case .missing: return [.required,.partial,.blocked].contains(setup(item))
            case .failed: return book.verdict(item.id) == .fail
            case .regression: return [.fail,.retest].contains(book.verdict(item.id))
            case .blocked: return book.verdict(item.id) == .blocked
            case .links: return item.kind.hasPrefix("Integration") || item.kind.hasPrefix("Connection")
            case .auto: return item.kind == "Diagnostic"
            case .speed,.stress: return item.kind == "Endurance" || item.source.contains("Stability") || item.source.contains("Portrait")
            case .offline: return item.title.localizedCaseInsensitiveContains("offline") || item.kind == "Storage"
            case .recovery: return item.source.contains("Recovery") || item.source.contains("Backup") || item.id == "auto.Storage"
            case .security: return item.kind == "Security"
            case .friday: return ["Voice","Friday","Memory"].contains(item.kind) || item.id == "auto.Friday"
            case .watch: return item.kind == "Apple Watch" || item.id.hasPrefix("connection.watch")
            case .accessibility: return ["Button","Gesture","Control","Input","Navigation"].contains(item.kind)
            }
        }
    }
}

// Present from the initiating navigation level. Settings and quick commands
// already use sheets and cannot present a second cover from the tab root.
enum GuidePresenter { case root,center,detail }

struct GuidePresentation:ViewModifier {
    @ObservedObject private var store = VerificationStore.shared
    let host:GuidePresenter
    init(host:GuidePresenter) { self.host = host }
    func body(content:Content) -> some View {
        content.fullScreenCover(isPresented:Binding(get:{
            store.guideHost == host && store.activeGuidance
        },set:{ presented in
            if !presented && store.guideHost == host && store.activeGuidance { store.moveGuide(.pause) }
        })) { GuidedWalkthrough().modifier(OrbitSheet()) }
    }
}

struct VerificationHost:ViewModifier {
    @ObservedObject private var store = VerificationStore.shared
    @Environment(\.scenePhase) private var phase
    func body(content:Content) -> some View {
        content.task { await store.start() }
            .modifier(GuidePresentation(host:.root))
            .onReceive(ConnectionEngine.shared.$ledger) { value in store.importProbes(value.records) }
            .onChange(of:phase) { _,next in if next == .background { store.suspendGuide() } }
            .orbitSheet(isPresented:$store.showing) {
                NavigationStack {
                    VerificationCenter()
                        .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { store.showing = false } } }
                }
            }
    }
}

struct TechnicalVerification:View {
    @ObservedObject private var store = VerificationStore.shared
    @ObservedObject private var crash = Stability.shared
    @ObservedObject private var connections = ConnectionEngine.shared
    @State private var report = false
    @State private var directive = false
    @State private var savingPoint = false
    @State private var recovering = false
    private var rows:[VerificationItem] {
        let visible = store.results(store.filters)
        let scoped = store.selectedVerdict == nil ? visible : visible.filter { store.book.verdict($0.id) == store.selectedVerdict }
        return store.alphabetical ? scoped.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : scoped
    }
    private var counts:some View {
        let results = store.book.counts(store.items.map(\.id))
        let setups = store.items.map { store.setup($0) }.filter { $0 != .exempt }
        let passed = results[.pass,default:0]
        let failed = results[.fail,default:0]
        let tried = passed+failed
        let applicable = store.items.count-results[.exempt,default:0]
        let ready = setups.filter { $0 == .ready }.count
        return Section("Build "+store.book.build) {
            if let change = store.book.changes.last {
                Text(change.previous.isEmpty ? "First verification baseline on this device" : "Previous build "+change.previous)
                Text("\(change.added.count) new · \(change.modified.count) affected · \(change.removed.count) removed").font(.caption)
            }
            metric("Setup requirements",ready,setups.count)
            metric("Verification coverage",tried,applicable)
                .accessibilityElement(children:.combine)
                .accessibilityIdentifier("verification.coverage")
            metric("Pass rate among tested",passed,tried)
            Text("\(passed) passed · \(failed) failed · \(results[.blocked,default:0]) blocked · \(results[.untested,default:0]) untested · \(results[.retest,default:0]) retest").font(.footnote)
            Text("Source entries include internal operations requiring developer review. A route check never verifies the controls inside it.").font(.caption).foregroundStyle(.secondary)
            LabeledContent("Crash and hang reports",value:String(crash.reports.count))
            LabeledContent("Network",value:connections.network)
            let probes = ConnectionAdapter.allCases.compactMap { connections.latest($0) }.filter { $0.build == store.book.build }
            let probeCount = ConnectionAdapter.allCases.filter { $0.probe != nil }.count
            LabeledContent("Confirmed remote probes",value:"\(probes.filter(\.passed).count) / \(probeCount)")
            let friday = store.items.filter { ["Voice","Friday","Memory"].contains($0.kind) }
            LabeledContent("Friday checks passed",value:"\(friday.filter { store.book.verdict($0.id) == .pass }.count) / \(friday.count)")
            if !store.running.isEmpty { ProgressView("Testing "+store.running.sorted().joined(separator:", ")) }
            if store.saving { ProgressView("Saving encrypted history") }
        }
    }
    private func metric(_ name:String,_ n:Int,_ total:Int) -> some View {
        VStack(alignment:.leading) {
            LabeledContent(name,value:total > 0 ? "\(n) / \(total)" : "No results")
            if total > 0 { ProgressView(value:Double(n)/Double(total)) }
        }
    }
    private var actions:some View {
        Section("Next steps") {
            if let problem = store.items.first(where:{ store.book.verdict($0.id) == .fail }) {
                NavigationLink("Review failure • "+problem.title) { VerificationDetail(item:problem) }
            }
            if let current = store.active {
                NavigationLink("Resume • "+current.title) { VerificationDetail(item:current) }
            }
            NavigationLink("Continue Life Setup") { LifeSetup() }
            NavigationLink("Run automatic diagnostics") { StabilityDesk(automatic:true) }
            NavigationLink("Connections and recovery") { ConnectionCommandCenter() }
            NavigationLink("Crash, notification and endurance tests") { StabilityDesk() }
            Button("Review this build") {
                store.query = ""; store.category = ""; store.selectedVerdict = nil; store.filters = .update
            }
            Button("Retest unresolved failures") {
                store.query = ""; store.category = ""; store.selectedVerdict = nil; store.filters = .failed
            }
            DisclosureGroup("Verification history recovery") {
                Text("Encrypted on this installation only. Merging preserves current results and requires rechecking restored passes.")
                    .font(.caption)
                Button("Save checkpoint") { savingPoint = true }
                    .confirmationDialog("Replace the local verification checkpoint?",isPresented:$savingPoint) {
                        Button("Save checkpoint") { store.snapshot(recover:false) }
                    }
                Button("Merge missing evidence") { recovering = true }
                    .confirmationDialog("Add missing records from this device’s checkpoint?",isPresented:$recovering) {
                        Button("Merge missing evidence") { store.snapshot(recover:true) }
                    }
            }.disabled(store.saving || store.recoveryBusy || store.items.isEmpty)
            Button("Preview report for this selection") { directive = false; report = true }
            Button("Generate Codex Repair Directive") { directive = true; report = true }
        }
    }
    private var filters:some View {
        Section("Master checklist") {
            Picker("Mode",selection:$store.filters) {
                ForEach(ReviewMode.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }
            if store.filters == .custom {
                Picker("Workspace",selection:$store.workspace) {
                    Text("Choose a workspace").tag(0)
                    ForEach(WorkspaceEntry.all) { entry in Text(entry.title).tag(entry.id) }
                }
            }
            Picker("Category",selection:$store.category) {
                Text("All categories").tag("")
                ForEach(Set(store.items.map(\.kind)).sorted(),id:\.self) { Text($0).tag($0) }
            }
            Picker("Result",selection:$store.selectedVerdict) {
                Text("All results").tag(TestVerdict?.none)
                ForEach(TestVerdict.allCases.filter { $0 != .running },id:\.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            Toggle("Alphabetical order",isOn:$store.alphabetical)
        }
    }
    var body:some View {
        let selected = rows
        List {
            if !store.notice.isEmpty {
                Text(store.notice)
                if store.items.isEmpty || store.notice.contains("memory only") { Button("Retry") { if store.items.isEmpty { Task { await store.start() } } else { store.persist() } } }
            }
            if store.loading { ProgressView("Checking this build") }
            counts
            actions
            filters
            Section("\(selected.count) entries") {
                ForEach(selected) { item in
                    NavigationLink {
                        VerificationDetail(item:item)
                    } label: {
                        VStack(alignment:.leading,spacing:5) {
                            Text(verbatim:item.title).lineLimit(3)
                            Text(item.kind+" · "+store.book.verdict(item.id).rawValue).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if selected.isEmpty { Text("No matching entries. Check the mode and filters.") }
            }
        }
        .navigationTitle("Startup & Verification")
        .searchable(text:$store.query,prompt:"Name, feature ID or source")
        .scrollDismissesKeyboard(.interactively)
        .task { await store.start(); store.refreshSetup() }
        .onDisappear { store.checkpoint() }
        .sheet(isPresented:$report) {
            VerificationExport(items:directive ? store.items.filter { [.fail,.blocked].contains(store.book.verdict($0.id)) } : selected,
                               book:store.book,directive:directive)
        }
    }
}

struct VerificationDetail:View {
    @State private var item:VerificationItem
    init(item:VerificationItem) { _item = State(initialValue:item) }
    @ObservedObject private var store = VerificationStore.shared
    @ObservedObject private var connections = ConnectionEngine.shared
    @State private var note = ""
    @State private var presenting = false
    @State private var expanded = true
    @State private var listening = false
    @State private var status = ""
    @State private var mic:Task<Void,Never>?
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.scenePhase) private var phase
    private var route:WorkspaceEntry? { WorkspaceEntry.all.first { $0.id == item.route } }
    private var adapter:ConnectionAdapter? {
        ConnectionAdapter.allCases.first { item.id == $0.id || item.id.hasPrefix($0.id+".") }
    }
    private var ready:Bool {
        route != nil || item.kind == "Character observation" || item.setupOnly || adapter != nil || item.kind == "Diagnostic" || item.kind == "Alert observation" || item.kind == "Endurance" || item.kind == "Appearance" || item.kind == "Voice"
    }
    @ViewBuilder private var target:some View {
        if adapter != nil || ["setup.6","setup.7"].contains(item.id) { ConnectionCommandCenter() }
        else if let route { route.screen }
        else if item.kind == "Character observation" { FridayPreferences() }
        else if item.id == "setup.5" { PersonalAppleDesk() }
        else if item.id == "setup.8" || item.kind == "Voice" { FridayPreferences() }
        else if item.id == "setup.9" { FridayAutonomyDesk() }
        else if item.id == "setup.10" { NativeAlerts() }
        else if item.id == "setup.11" || item.kind == "Appearance" { AppearanceStudio() }
        else if item.id == "setup.12" { PermissionDesk() }
        else if item.id == "setup.13" { MoreScreen() }
        else if item.kind == "Endurance" { StabilityDesk(requestedDuration:Int(item.id.dropFirst(9))) }
        else if item.id == "setup.15" || item.kind == "Alert observation" { StabilityDesk() }
        else if item.kind == "Diagnostic" { StabilityDesk(automatic:true) }
        else if item.id.hasPrefix("life.") { LifeSetup(requestedField:String(item.id.dropFirst(5))) }
        else if item.setupOnly { LifeSetup() }
    }
    private func result(_ value:TestVerdict,_ method:String = "User") {
        if value == .pass,let restriction = item.humanPassRestriction { status = restriction; return }
        store.mark(item,value,note,method:method)
        note = ""
        status = value.rawValue+" • "+method
    }
    private func listen() {
        guard !voice.speaking,!voice.listening,!listening else { return }
        listening = true
        mic = Task {
            defer { listening = false; mic = nil }
            do {
                let words = try await voice.listenOnce(localOnly:true)
                guard !Task.isCancelled else { return }
                switch words.lowercased().trimmingCharacters(in:.whitespacesAndNewlines.union(.punctuationCharacters)) {
                case "pass": result(.pass,"User voice")
                case "fail": result(.fail,"User voice")
                case "blocked": result(.blocked,"User voice")
                case "setup complete","set up complete":
                    guard !item.id.hasPrefix("life.") else { status = "Review this answer in Life Setup."; return }
                    store.saveSetup(item,.ready); status = "User marked setup complete"
                default: status = "No result recorded. Say pass, fail or blocked."
                }
            } catch { status = "Voice unavailable. Use the result buttons." }
        }
    }
    private func stopMic() {
        if mic != nil { mic?.cancel(); mic = nil; voice.stop() }
    }
    private var controls:some View {
        VStack(alignment:.leading) {
            HStack {
                Button("Pass") { result(.pass) }.disabled(item.humanPassRestriction != nil)
                Button("Fail") { result(.fail) }
                Button("Blocked") { result(.blocked) }
                Button { if listening { stopMic() } else { listen() } } label: {
                    Image(systemName:listening ? "stop.fill" : "mic")
                }.accessibilityLabel(listening ? "Stop listening" : "Mark result by voice")
                    .disabled(!listening && (voice.speaking || voice.listening))
            }.buttonStyle(.bordered)
            if let reason = item.humanPassRestriction { Text(reason).font(.footnote) }
            if !status.isEmpty {
                Text(status).font(.caption)
                if !presenting {
                    Button("Next test") {
                        if let next = store.next(after:item) {
                            item = next; store.select(next); note = ""; status = ""
                        } else { status = "End of selection" }
                    }
                }
            }
        }
    }
    private var instructions:some View {
        Section("Verify") {
            Text(item.steps)
            Button("Read instructions aloud") {
                mic = Task {
                    defer { mic = nil }
                    do { try await voice.speak(item.title+". "+item.steps+" Expected. "+item.outcome) }
                    catch { status = "Speech unavailable. Use the text instructions." }
                }
            }.disabled(voice.listening || voice.speaking || UserDefaults.standard.bool(forKey:"singularity.mute") || UserDefaults.standard.bool(forKey:"singularity.sleep") || FridayPersonality.isQuiet)
            Text("Expected").font(.headline)
            Text(item.outcome)
            if let adapter {
                Text(adapter.coverage)
                if let latest = connections.latest(adapter) {
                    Text("Service probe • "+latest.when.formatted()+" • "+latest.summary)
                    Text("A probe does not verify this entire scenario.").font(.caption)
                }
            }
            if ready {
                Button("Open feature and guide me") { presenting = true }
                if adapter != nil {
                    NavigationLink("Review connection or retry a probe") { ConnectionCommandCenter() }
                }
            }
            else { Text("Internal or unmapped control. Review the source reference and test in its host.").font(.caption) }
            TextField("Actual behavior or comment",text:$note,axis:.vertical).lineLimit(2...6)
            Text("Comments are kept locally and omitted from exports.").font(.caption)
            controls
            Button("Not applicable") { result(.exempt) }
            Button("Request retest") { result(.retest) }
        }
    }
    var body:some View {
        List {
            Section {
                Text(verbatim:item.title).font(.title3.bold())
                Button("Guide this item") { store.beginGuide(.custom,selection:[item.id],host:.detail) }
                Text(item.id+" · "+item.source).font(.caption).textSelection(.enabled)
                Text(item.requirement)
                if !item.dependencies.isEmpty { Text("Depends on "+item.dependencies.joined(separator:", ")).font(.caption) }
                if item.id.hasPrefix("life.") { LabeledContent("Life Setup",value:store.setup(item).rawValue) }
                else {
                    Picker("Configuration",selection:Binding(get:{store.setup(item)},set:{store.saveSetup(item,$0)})) {
                        ForEach(SetupState.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }
                }
            }
            instructions
            Section("History") {
                ForEach((store.book.history[item.id] ?? []).reversed()) { event in
                    VStack(alignment:.leading) {
                        Text(event.status.rawValue+" · "+event.method).bold()
                        Text(event.build+" · "+event.time.formatted()).font(.caption)
                        Text(event.evidence).font(.caption)
                        if !event.comment.isEmpty { Text(verbatim:event.comment).privacySensitive() }
                    }
                }
            }
        }
        .navigationTitle("Verification").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .modifier(GuidePresentation(host:.detail))
        .onAppear { store.select(item) }
        .onDisappear { stopMic() }
        .onChange(of:phase) { _,p in if p != .active { stopMic() } }
        .onChange(of:presenting) { _,open in
            if !open { stopMic(); store.refreshSetup() }
        }
        .orbitSheet(isPresented:$presenting) {
            NavigationStack { target }
                .safeAreaInset(edge:.top) {
                    VStack(alignment:.leading) {
                        HStack {
                            Button(expanded ? "Collapse" : "Test guide") { expanded.toggle() }
                            Spacer()
                            Button("Return to test") { presenting = false }
                        }
                        if expanded {
                            Text(verbatim:item.title).font(.headline)
                            ScrollView { Text(item.steps+" "+item.outcome) }.frame(maxHeight:95)
                            controls
                        }
                    }.padding(10).background(.regularMaterial)
                }
        }
    }
}

struct VerificationHomeLink:View {
    var body:some View {
        NavigationLink("Startup & Verification") { VerificationCenter() }
            .accessibilityIdentifier("verification.open")
    }
}

extension VerificationStore {
    var activeGuidance:Bool { book.guidance?.presentsGuide(requested:guideOpen,resolvedID:step?.id) == true }
    var step:VerificationItem? { book.guidance?.current.flatMap { index[$0] } }
    func rebuildGuide() {
        let session = book.guidance ?? GuideSession()
        pendingGuide = session.queue(items,ledger:book,setup:observations,draft:draftKey)
    }
    func beginGuide(_ mode:GuideMode,route:Int = 0,selection:Set<String> = [],minutes:Int = 5,host:GuidePresenter = .root) {
        guard !items.isEmpty else { return }
        var session = GuideSession(mode:mode,selection:selection,route:route,build:book.build,minutes:minutes)
        if mode == .custom,selection.count == 1 { session.current = selection.first }
        book.guidance = session
        resumeGuide(host:host)
    }
    func resumeGuide(host:GuidePresenter = .root) {
        guard !items.isEmpty else { return }
        refreshSetup()
        var session = book.guidance ?? GuideSession()
        session.migrate(book.build)
        session.paused = false
        book.guidance = session
        selectStep()
        guard step != nil else { return }
        if !guideOpen { guideHost = showing && host == .root ? .center : host }
        guideOpen = true
    }
    func suspendGuide() {
        if guideOpen { moveGuide(.pause) }
        else { persist() }
        showing = false
    }
    private func selectStep() {
        rebuildGuide()
        if step == nil { book.guidance?.current = pendingGuide.first }
        if step == nil { guideOpen = false }
        persist()
    }
    func moveGuide(_ intent:GuideIntent) {
        switch intent {
        case .previous:book.guidance?.previous()
        case .skip:book.guidance?.advance(deferItem:true)
        case .pause:
            book.guidance?.paused = true
            guideOpen = false
            persist()
            return
        case .resume:resumeGuide();return
        case .begin(let mode):beginGuide(mode);return
        case .retry:
            guard let id = step?.id else { return }
            book.guidance?.attempts[id,default:0] += 1
        }
        selectStep()
    }
    func guideCommand(_ intent:GuideIntent) -> String {
        guard !items.isEmpty else { showing = true;return "The checklist needs to load. Try again when ready." }
        if case .begin(let mode) = intent { beginGuide(mode);return mode.rawValue }
        if intent == .resume { resumeGuide();return step?.title ?? "No further steps in this queue." }
        guard book.guidance != nil else { return "Start a guided session first." }
        moveGuide(intent)
        if intent != .pause && !guideOpen { resumeGuide() }
        return intent == .pause ? "Paused guidance." : step?.title ?? "No further steps in this queue."
    }
    func noteGuide(_ text:String) {
        book.guidance?.comment = String(text.prefix(500))
        noteWriter?.cancel()
        noteWriter = Task { [weak self] in
            do { try await Task.sleep(for:.milliseconds(550)) } catch { return }
            self?.persist()
        }
    }
    func nextGuide(_ item:VerificationItem,answer:Bool = false,result:TestVerdict? = nil) {
        guard activeGuidance,step?.id == item.id else { return }
        if result == .pass,let restriction = item.humanPassRestriction { notice = restriction; return }
        if let result {
            #if targetEnvironment(simulator)
            let method = "User • simulator"
            #else
            let method = "User • device observation"
            #endif
            mark(item,result,book.guidance?.comment ?? "",method:method)
        }
        if answer { refreshSetup() }
        let configured = setup(item) == .ready || setup(item) == .exempt
        let resolved = item.setupOnly ? configured : book.verdict(item.id) == .pass
        guard resolved || answer || result != nil else { return }
        if !resolved && result != nil && (book.guidance?.attempts[item.id] ?? 0) < 1 {
            rebuildGuide()
            return
        }
        book.guidance?.advance(deferItem:!resolved)
        selectStep()
    }
    func revisitGuide() {
        guard book.guidance != nil else { return }
        book.guidance?.deferred.removeAll()
        resumeGuide(host:.center)
    }
}
