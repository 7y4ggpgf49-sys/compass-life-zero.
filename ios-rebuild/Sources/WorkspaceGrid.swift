import SwiftUI
import SwiftData

struct WorkspaceEntry: Identifiable {
    let id: Int
    let title, icon, group, terms: String
    @MainActor var symbol:String {
        UIImage(systemName:icon) == nil ? "square.grid.2x2" : icon
    }
    static func requested(_ phrase:String) -> Self? {
        let text = SpokenAction.normalized(phrase).lowercased()
        guard let prefix = ["open ", "go to ", "take me to ", "show my ", "navigate to ", "launch ", "switch to ", "bring up "].first(where:{ text.hasPrefix($0) }) else { return nil }
        let name = text == "show my code" ? "code" : String(text.dropFirst(prefix.count))
            .replacingOccurrences(of:"^my ",with:"",options:.regularExpression)
        if let id = FridayRegistry.deepLink(name) { return all.first { $0.id == id } }
        let aliases = ["code":"compass code","friday code":"compass code","alerts":"focus and alerts",
                       "focus":"focus and alerts","money":"finances","email":"mail",
                       "spreadsheets":"documents and spreadsheets","command center":"friday command center"]
        let extras = ["workload dashboard":"workload","friday settings":"action permissions","reply tracker":"replies","documents and sheets":"documents and spreadsheets","word":"documents and spreadsheets","excel":"documents and spreadsheets","pdf":"photos and pdf","planner comparison":"calendar comparison","analytics":"daily trends","code editor":"compass code","automation":"routines","habits":"progress and habits","notifications":"focus and alerts","budget":"finances","focus timer":"focus and alerts","permissions":"permissions and diagnostics","connection":"private ai connection"]
        let key = extras[name] ?? aliases[name] ?? name
        if let match = all.first(where:{ $0.title.lowercased() == key }) { return match }
        let matches = all.filter { $0.terms.split(separator:" ").contains(Substring(key)) }
        return matches.count == 1 ? matches.first : nil
    }
    static let availableIDs = Set(all.map(\.id))
    static let all: [Self] = {
        var result: [Self] = []
        result.append(WorkspaceEntry(id:1,title:"Life systems",icon:"square.grid.2x2",group:"Wellness",terms:""))
        result.append(WorkspaceEntry(id:2,title:"Insights and alerts",icon:"chart.bar",group:"Planning",terms:"analytics weekly notifications"))
        result.append(WorkspaceEntry(id:3,title:"Local specialists",icon:"person.3",group:"Research & AI",terms:"agent mission report"))
        result.append(WorkspaceEntry(id:4,title:"Tools",icon:"square.grid.3x3",group:"Utilities",terms:"calculator travel time zone"))
        result.append(WorkspaceEntry(id:5,title:"Progress and habits",icon:"flag",group:"Planning",terms:"streak daily check in"))
        result.append(WorkspaceEntry(id:6,title:"Documents and spreadsheets",icon:"tablecells",group:"Create",terms:"excel xlsx word docx sheet"))
        result.append(WorkspaceEntry(id:7,title:"Photos and PDF",icon:"photo",group:"Create",terms:"pictures images annotate scan"))
        result.append(WorkspaceEntry(id:8,title:"Daily log",icon:"chart.bar",group:"Wellness",terms:"water food journal expense"))
        result.append(WorkspaceEntry(id:9,title:"Studio",icon:"doc.text.viewfinder",group:"Create",terms:"draft text OCR"))
        result.append(WorkspaceEntry(id:10,title:"Agents",icon:"clock.arrow.circlepath",group:"Research & AI",terms:"job automation"))
        result.append(WorkspaceEntry(id:11,title:"Research and free AI",icon:"magnifyingglass",group:"Research & AI",terms:"sources internet news weather"))
        result.append(WorkspaceEntry(id:12,title:"Mail",icon:"envelope",group:"Connect",terms:"gmail inbox"))
        result.append(WorkspaceEntry(id:13,title:"Compose text or email",icon:"square.and.pencil",group:"Connect",terms:"sms messages contact"))
        result.append(WorkspaceEntry(id:14,title:"Import backup",icon:"square.and.arrow.down",group:"Utilities",terms:"web transfer"))
        result.append(WorkspaceEntry(id:15,title:"Tasks",icon:"checklist",group:"Planning",terms:""))
        result.append(WorkspaceEntry(id:16,title:"Goals",icon:"scope",group:"Planning",terms:""))
        result.append(WorkspaceEntry(id:17,title:"Calendar",icon:"calendar",group:"Planning",terms:""))
        result.append(WorkspaceEntry(id:18,title:"Reminders",icon:"bell.badge",group:"Planning",terms:"apple alerts"))
        result.append(WorkspaceEntry(id:19,title:"Memory",icon:"brain",group:"Research & AI",terms:"remember constellation"))
        result.append(WorkspaceEntry(id:20,title:"Encrypted sync",icon:"lock.shield",group:"Utilities",terms:"cloud vault"))
        result.append(WorkspaceEntry(id:21,title:"Finances",icon:"chart.line.uptrend.xyaxis",group:"Money",terms:"budget income bank chime"))
#if !PERSONAL_BUILD
        result.append(WorkspaceEntry(id:22,title:"Apple Health",icon:"heart.text.square",group:"Wellness",terms:""))
        result.append(WorkspaceEntry(id:23,title:"Apple Watch",icon:"applewatch",group:"Connect",terms:""))
#endif
        result.append(WorkspaceEntry(id:25,title:"Routines",icon:"repeat",group:"Planning",terms:"workflow automation"))
        result.append(WorkspaceEntry(id:26,title:"Profile",icon:"person.crop.circle",group:"Utilities",terms:""))
        result.append(WorkspaceEntry(id:27,title:"Health coach",icon:"heart.text.square",group:"Wellness",terms:"fitness workout training"))
        result.append(WorkspaceEntry(id:28,title:"Growth",icon:"leaf",group:"Wellness",terms:"skills xp"))
        result.append(WorkspaceEntry(id:29,title:"Projects",icon:"folder",group:"Planning",terms:""))
        result.append(WorkspaceEntry(id:30,title:"Milestones",icon:"target",group:"Planning",terms:""))
        result.append(WorkspaceEntry(id:31,title:"Practice",icon:"graduationcap",group:"Wellness",terms:"cards study"))
        result.append(WorkspaceEntry(id:32,title:"Documents",icon:"doc.text.magnifyingglass",group:"Create",terms:"files search pdf"))
        result.append(WorkspaceEntry(id:33,title:"Monitoring",icon:"antenna.radiowaves.left.and.right",group:"Research & AI",terms:"web changes"))
        result.append(WorkspaceEntry(id:34,title:"Google",icon:"link",group:"Connect",terms:"gmail calendar"))
        result.append(WorkspaceEntry(id:35,title:"Adaptive schedule",icon:"calendar.badge.clock",group:"Planning",terms:"time block"))
        result.append(WorkspaceEntry(id:36,title:"Evidence notebook",icon:"books.vertical",group:"Research & AI",terms:"citations claims"))
        result.append(WorkspaceEntry(id:37,title:"Bills",icon:"creditcard",group:"Money",terms:"subscriptions debt"))
        result.append(WorkspaceEntry(id:38,title:"Offline recovery",icon:"lock.doc",group:"Utilities",terms:"backup restore export"))
        result.append(WorkspaceEntry(id:39,title:"Saved chats",icon:"message",group:"Research & AI",terms:"friday conversations history"))
        result.append(WorkspaceEntry(id:40,title:"Money history",icon:"chart.xyaxis.line",group:"Money",terms:"assets net worth category limits"))
        result.append(WorkspaceEntry(id:41,title:"Guided programs",icon:"book",group:"Wellness",terms:"learning courses"))
        result.append(WorkspaceEntry(id:42,title:"Calendar comparison",icon:"calendar.badge.plus",group:"Planning",terms:"conflicts availability meetings"))
        result.append(WorkspaceEntry(id:43,title:"CSV transactions",icon:"tray.and.arrow.down",group:"Money",terms:"reconcile bank import"))
        result.append(WorkspaceEntry(id:44,title:"Related memories",icon:"brain.head.profile",group:"Research & AI",terms:"semantic search"))
        result.append(WorkspaceEntry(id:45,title:"Graphics",icon:"photo.artframe",group:"Utilities",terms:"studio vision photo png"))
        result.append(WorkspaceEntry(id:46,title:"Saved shortcuts",icon:"command",group:"Connect",terms:"apple siri run"))
        result.append(WorkspaceEntry(id:47,title:"Compass Cloud",icon:"cloud",group:"Connect",terms:"account jobs schedule inbox backup"))
        result.append(WorkspaceEntry(id:48,title:"Daily review",icon:"sun.horizon",group:"Planning",terms:"report accountability reflections briefing"))
        result.append(WorkspaceEntry(id:49,title:"Daily trends",icon:"chart.xyaxis.line",group:"Planning",terms:"dashboard insights analytics charts wellness spending"))
        result.append(WorkspaceEntry(id:50,title:"Friday command center",icon:"sparkles",group:"Research & AI",terms:"decision time audit planning memory specialist"))
        result.append(WorkspaceEntry(id:51,title:"Life projects",icon:"suitcase",group:"Planning",terms:"people travel housing relationships career research vehicle creative"))
        result.append(WorkspaceEntry(id:52,title:"Money and wellness",icon:"heart.text.square",group:"Wellness",terms:"budget meal training 365 habits mood"))
        result.append(WorkspaceEntry(id:53,title:"Focus and alerts",icon:"bell",group:"Planning",terms:"push live activity timer pomodoro quiet notifications reminders"))
        result.append(WorkspaceEntry(id:54,title:"Day in focus",icon:"circle.hexagongrid",group:"Planning",terms:"tour timeline biometric studio"))
        result.append(WorkspaceEntry(id:55,title:"Compass code",icon:"chevron.left.forwardslash.chevron.right",group:"Utilities",terms:"friday rules code editor source"))
        result.append(Self(id:56,title:"Workload",icon:"chart.bar.xaxis",group:"Planning",terms:"dashboard capacity"))
        result.append(Self(id:57,title:"Action permissions",icon:"checkmark.shield",group:"Research & AI",terms:"autonomy history"))
        result.append(Self(id:58,title:"Replies",icon:"envelope.badge",group:"Connect",terms:"tracker"))
        result.append(Self(id:59,title:"Memory audit",icon:"clock.arrow.circlepath",group:"Research & AI",terms:"timeline"))
        result.append(Self(id:60,title:"Workflow recovery",icon:"arrow.clockwise",group:"Utilities",terms:"retry"))
        result.append(Self(id:61,title:"Permissions and diagnostics",icon:"stethoscope",group:"Utilities",terms:"diagnostics"))
        result.append(Self(id:62,title:"Private AI connection",icon:"network",group:"Connect",terms:"backend"))
        result.append(Self(id:63,title:"Bill outlook",icon:"chart.bar",group:"Planning",terms:"bills forecast"))
        result.append(Self(id:64,title:"Storage integrity",icon:"externaldrive.badge.checkmark",group:"Utilities",terms:"audit"))
        result.append(Self(id:65,title:"Offline coach",icon:"list.bullet",group:"Research & AI",terms:"coaching"))
        result.append(Self(id:66,title:"Command guide",icon:"text.bubble",group:"Research & AI",terms:"friday commands registry help"))
        result.append(Self(id:67,title:"Focus sessions",icon:"timer",group:"Planning",terms:"productivity stopwatch"))
        result.append(Self(id:68,title:"Activity",icon:"waveform.path.ecg",group:"Utilities",terms:"status missions operations approval review connection sync history pending failed background"))
        return result
    }()
    @MainActor var screen: some View {
        destination.background { CompassSky() }.pageIdentity(title).modifier(StudioRoute(id:id)).studioScope(String(id)).onAppear {
            FridayNavigation.visit(id,allowed:Self.availableIDs,in:.standard)
        }
    }
    @MainActor @ViewBuilder private var destination: some View {
        switch id {
        case 1: LifeModules()
        case 2: WeeklyInsights()
        case 3: SpecialistDesk()
        case 4: ToolLibrary()
        case 5: ProgressDesk()
        case 6: OfficeDesk()
        case 7: MediaDesk()
        case 8: DailyBook()
        case 9: NativeStudio()
        case 10: AgentDesk()
        case 11: ResearchDesk()
        case 12: MailDesk()
        case 13: MessageDesk()
        case 14: ArchiveImport()
        case 15: TasksScreen()
        case 16: GoalsScreen()
        case 17: NativeCalendarScreen()
        case 18: NativeReminderScreen()
        case 19: NativeMemoryScreen()
        case 20: NativeVaultSettingsScreen()
        case 21: NativeFinanceScreen()
#if !PERSONAL_BUILD
        case 22: NativeHealthScreen()
        case 23: NativeWatchScreen()
#endif
        case 25: RoutineDesk()
        case 26: ProfileInterview()
        case 27: HealthCoach()
        case 28: GrowthDesk()
        case 29: ProjectDesk()
        case 30: GoalDesk()
        case 31: PracticeDesk()
        case 32: DocumentIndex()
        case 33: ResearchMonitor()
        case 34: GoogleDesk()
        case 35: AdaptivePlanner()
        case 36: EvidenceDesk()
        case 37: BillDesk()
        case 38: LocalRecovery()
        case 39: ConversationArchive()
        case 40: MoneyHistory()
        case 41: GuidedPractice()
        case 42: CombinedPlanner()
        case 43: LedgerImport()
        case 44: LocalSemanticSearch()
        case 45: CreativeTools()
        case 46: SavedShortcuts()
        case 47: CloudDesk()
        case 48: ReviewJournal()
        case 49: TrendsDashboard()
        case 50: CommandCenterDesk()
        case 51: LifeProjectsDesk()
        case 52: VitalityDesk()
        case 53: NativeAlerts()
        case 54: CompassShowcase()
        case 55: FridayCodeDesk()
        case 56: WorkloadDesk()
        case 57: FridayAutonomyDesk()
        case 58: FridayReplyDesk()
        case 59: FridayMemoryAudit()
        case 60: WorkflowRecoveryDesk()
        case 61: PermissionDesk()
        case 62: NativeBackendSettingsScreen()
        case 63: BillOutlook()
        case 64: StorageAudit()
        case 65: FridayCoaching()
        case 66: FridayRegistryGuide()
        case 67: ScrollView { FocusTimerPanel().padding() }.navigationTitle("Focus sessions")
        case 68: NativeActivityCenter()
        default: ContentUnavailableView("Workspace unavailable",systemImage:"questionmark.folder")
        }
    }
}

struct WorkspaceGrid: View {
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo:.subheadline) private var minimumWidth: CGFloat = 145
    @AppStorage("workspace.pins") private var pins = ""
    @AppStorage("workspace.recent") private var recent = ""
    @AppStorage("workspace.frequency") private var frequency = false
    @AppStorage("workspace.visits") private var visits = ""
    @AppStorage("workspace.track") private var track = false
    @AppStorage("workspace.compact") private var compact = false
    @AppStorage("workspace.alpha") private var alpha = false
    @State private var query = ""
    @AppStorage("saved.WorkspaceGrid.group") private var group = "All"
    @State private var customize = false
    private let catalog = WorkspaceEntry.all
    private func ids(_ raw: String) -> [Int] {
        raw.split(separator:",").compactMap { Int($0) }
    }
    private func encode(_ values: [Int]) -> String {
        FridayNavigation.mergingPins(values,into:pins,allowed:WorkspaceEntry.availableIDs)
    }
    private var favorites: [Int] { FridayNavigation.uniquePins(pins,allowed:WorkspaceEntry.availableIDs) }
    private var groups: [String] {
        ["All","Pinned"] + (track ? ["Recent"] : []) + (frequency ? ["Frequent"] : []) + Set(catalog.map(\.group)).sorted()
    }
    private var results: [WorkspaceEntry] {
        let words = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var entries = catalog.filter { entry in
            let name = [entry.title,entry.group,entry.terms].joined(separator:" ")
            return words.allSatisfy { name.localizedCaseInsensitiveContains($0) }
        }
        if group == "Frequent",frequency {
            return FridayNavigation.frequent(visits,allowed:WorkspaceEntry.availableIDs).compactMap { id in entries.first { $0.id == id } }
        }
        if group == "Recent" || group == "Pinned" {
            let ordered = group == "Recent" ? FridayNavigation.uniquePins(recent,allowed:WorkspaceEntry.availableIDs) : favorites
            return ordered.compactMap { id in entries.first { $0.id == id } }
        }
        if group != "All" { entries.removeAll { $0.group != group } }
        if alpha { entries.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
        return entries
    }
    private func toggle(_ id:Int) {
        var selected = favorites
        if selected.contains(id) { selected.removeAll { $0 == id } } else { selected.append(id) }
        pins = encode(selected)
    }
    private func card(_ item:WorkspaceEntry) -> some View {
        let pinned = favorites.contains(item.id)
        return NavigationLink {
            item.screen.onAppear { FridayLocation.shared.area = item.title }
                .onDisappear { if FridayLocation.shared.area == item.title { FridayLocation.shared.area = nil } }
        } label: {
            if compact || type.isAccessibilitySize {
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        Image(systemName:item.symbol)
                        if !type.isAccessibilitySize { Text(item.title) }
                        Spacer(minLength:4)
                        if pinned { Image(systemName:"pin.fill") }
                        Image(systemName:"chevron.right").font(.caption)
                    }
                    if type.isAccessibilitySize { Text(item.title).fixedSize(horizontal:false,vertical:true) }
                }.multilineTextAlignment(.leading).foregroundStyle(Atlas.accent)
                    .padding().compassCard(14).fridayLens()
            } else {
                WorkspaceCard(title:item.title,icon:item.symbol,index:item.id,pinned:pinned)
            }
        }.buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(pinned ? "Pinned" : "")
        .contextMenu {
            Button(pinned ? "Unpin" : "Pin workspace") { toggle(item.id) }
            Button("Copy Friday link") { UIPasteboard.general.string = "Open compass://workspace/" + String(item.id) }
        }
        .accessibilityAction(named:Text(pinned ? "Unpin" : "Pin workspace")) { toggle(item.id) }
    }
    @ViewBuilder private var filters: some View {
        if type.isAccessibilitySize {
            Picker("Workspace category",selection:$group) {
                ForEach(groups,id:\.self) { name in Text(name).tag(name) }
            }.pickerStyle(.menu).padding(.horizontal)
        } else {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(groups,id:\.self) { name in
                        Button { group = name } label: {
                            HStack {
                                if group == name { Image(systemName:"checkmark").accessibilityHidden(true) }
                                Text(name)
                            }.padding(.horizontal,14).frame(minHeight:44)
                                .foregroundStyle(group == name ? Color.white : Color.primary)
                                .background(group == name ? Atlas.accent : Atlas.panel,in:Capsule())
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(group == name ? .isSelected : [])
                    }
                }.padding(.horizontal)
            }
        }
    }
    private var controls: some View {
        Menu {
            Button("Manage pinned workspaces") { customize = true }
            Toggle("Compact rows",isOn:$compact)
            Toggle("Alphabetical order",isOn:$alpha)
            Toggle("Rank frequent workspaces on device",isOn:$frequency)
            if frequency { Button("Clear frequency history",role:.destructive) { visits = "" } }
            Toggle("Remember recent workspaces on device",isOn:$track)
            if track { Button("Clear recent workspaces",role:.destructive) { recent = "" } }
            NavigationLink("Search personal records") { RecordFinder() }
        } label: { Label("Organize",systemImage:"slider.horizontal.3") }
    }
    private var editor: some View {
        NavigationStack {
            CompassList("WorkspaceGrid",["Pinned • drag to reorder", "Available"]) {
                Section("Pinned • drag to reorder") {
                    ForEach(favorites,id:\.self) { id in
                        if let item = catalog.first(where:{ $0.id == id }) { Text(item.title) }
                    }
                    .onMove { from,to in
                        var list = favorites
                        list.move(fromOffsets:from,toOffset:to)
                        pins = encode(list)
                    }.onDelete { offsets in
                        var list = favorites
                        list.remove(atOffsets:offsets)
                        pins = encode(list)
                    }
                }.id("Pinned • drag to reorder")
                Section("Available") {
                    ForEach(catalog.filter { !favorites.contains($0.id) }) { item in
                        Button { toggle(item.id) } label: { Label(item.title,systemImage:"plus.circle") }
                    }
                }.id("Available")
            }.environment(\.editMode,.constant(.active))
                .pageIdentity("WorkspaceGrid").navigationTitle("Pinned")
                .toolbar { Button("Done") { customize = false } }
        }
    }
    var body: some View {
        let entries = results
        let width = max(145, minimumWidth)
        ScrollView {
            filters
            if !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                VStack(alignment:.leading,spacing:4) {
                    NavigationLink { RecordFinder(search:query) } label: {
                        Label("Search personal records",systemImage:"doc.text.magnifyingglass").frame(minHeight:44)
                    }
                    NavigationLink { FridayRegistryGuide(search:query) } label: {
                        Label("Search Friday commands",systemImage:"text.bubble").frame(minHeight:44)
                    }
                    if group != "All" {
                        Button("Search all workspaces") { group = "All" }.frame(minHeight:44)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal)
            }
            Text("\(entries.count) workspaces").font(.footnote).foregroundStyle(Atlas.muted).fridayLens()
                .frame(maxWidth:.infinity, alignment:.leading).padding(.horizontal)
            if entries.isEmpty {
                ContentUnavailableView {
                    Label("No workspaces here",systemImage:"square.grid.2x2")
                } description: { Text(group == "Frequent" && query.isEmpty ? "Revisit a workspace to see it here. Ranking uses up to 40 visits on this device." : "Try a different filter or search.") } actions: {
                    if group == "Pinned" { Button("Choose pins") { customize = true } }
                    Button("Show all") { query = ""; group = "All" }
                }
            }
            LazyVGrid(columns:compact || type.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum:width),spacing:12)],spacing:12) {
                ForEach(entries) { item in card(item) }
            }.padding(16)
            #if PERSONAL_BUILD
            Text("HealthKit, Watch and widgets require the full signed build.").font(.footnote).foregroundStyle(.secondary).padding()
            #endif
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }.searchable(text:$query,prompt:"Find a workspace or tool")
            .toolbar { ToolbarItem(placement:.topBarTrailing) { controls } }
            .orbitSheet(isPresented:$customize) { editor }
            .onAppear { if !groups.contains(group) { group = "All" } }
            .onChange(of:frequency) { _,enabled in
                if !enabled { visits = ""; if group == "Frequent" { group = "All" } }
            }
            .onChange(of:track) { _,enabled in
                if !enabled { recent = ""; if group == "Recent" { group = "All" } }
            }
    }
}

private struct RecordFinder: View {
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query(sort:\CompassGoal.updatedAt,order:.reverse) private var goals:[CompassGoal]
    @Query(sort:\CompassMemory.updatedAt,order:.reverse) private var memories:[CompassMemory]
    @State private var term:String
    init(search:String = "") { _term = State(initialValue:search) }
    @State private var closed = false
    @State private var showNotes = false
    @State private var task: CompassTask?
    @State private var memory: CompassMemory?
    private var query: String { term.trimmingCharacters(in:.whitespacesAndNewlines) }
    var body: some View {
        CompassList {
            if !query.isEmpty {
                HStack {
                    Label("Local matches",systemImage:"magnifyingglass")
                    Spacer()
                    Button("Clear search") { term = "" }.buttonStyle(.bordered)
                }
            }
            Section {
                Toggle("Include completed",isOn:$closed)
                Toggle("Search memory text",isOn:$showNotes)
                Text("Local search only. Up to 50 results per section.").font(.caption)
            }
            if !query.isEmpty {
                Section("Tasks") {
                    ForEach(tasks.filter { (closed || !$0.isComplete) && $0.title.localizedCaseInsensitiveContains(query) }.prefix(50)) { item in
                        Button { task = item } label: {
                            VStack(alignment:.leading) {
                                Text(item.title).fridayLens()
                                Text(item.isComplete ? "Completed" : item.dueDate.formatted()).font(.caption).fridayLens(.deadline)
                            }
                        }
                    }
                }
                Section("Goals") {
                    ForEach(goals.filter { (closed || !$0.isComplete) && ($0.title + " " + $0.detail).localizedCaseInsensitiveContains(query) }.prefix(50)) { item in
                        DisclosureGroup(item.title) {
                            Text(item.detail).textSelection(.enabled)
                            Text(item.isComplete ? "Completed" : "Open").font(.caption).fridayLens()
                        }
                    }
                }
                if showNotes {
                    Section("Memory") {
                        ForEach(memories.filter { ($0.title + " " + $0.content).localizedCaseInsensitiveContains(query) }.prefix(50)) { item in
                            Button(item.title) { memory = item }
                        }
                    }
                }
            }
        }.searchable(text:$term,prompt:"Search titles and details")
        .pageIdentity("RecordFinder").navigationTitle("Personal records")
        .orbitSheet(item:$task) { AddTaskSheet(original:$0) }
        .orbitSheet(item:$memory) { AddNativeMemorySheet(original:$0) }
    }
}
