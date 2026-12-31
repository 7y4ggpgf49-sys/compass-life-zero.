import SwiftUI
import LocalAuthentication
import SwiftData

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var inbox = FridayShortcutInbox.shared
    @ObservedObject private var recovery = Stability.shared
    @Environment(\.modelContext) private var context
    @State private var showReport = false
    @State private var saveFailure = false
    @State private var attemptedVoice:UUID?
    @State private var unlocked = false
    @State private var authenticating = false
    @State private var returning = false
    @State private var status = "Your day, in focus."
    @StateObject private var backend = CompassBackend()
    @StateObject private var voice = CompassVoice()
    @StateObject private var watch = CompassWatchBridge()

    var body: some View {
        Group {
            if unlocked {
                NativeCompassTabView(onLock: lock).modifier(VaultForegroundRetry())
                    .modifier(ConnectionLifecycle()).modifier(AppleLinkMonitor())
            } else {
                unlockView
            }
        }
        .privacySensitive()
        .safeAreaInset(edge:.top) {
            if unlocked && (recovery.notice || Stability.safe || saveFailure) {
                HStack {
                    Button(saveFailure ? "Save failed • retry" : (Stability.safe ? "Recovery mode" : "Review interrupted session")) {
                        if saveFailure { flush() } else { showReport = true }
                    }
                    if !Stability.safe && !saveFailure { Button("Dismiss") { recovery.notice = false } }
                }.padding(8).background(.regularMaterial)
            }
        }
        .sheet(isPresented:$showReport) {
            NavigationStack { StabilityDesk().toolbar { Button("Done") { showReport = false; recovery.notice = false } } }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in recovery.mark(.memoryWarning) }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.willTerminateNotification)) { _ in recovery.mark(.exit) }
        .accessibilityHidden(unlocked && scenePhase != .active)
        .overlay {
            if unlocked && scenePhase != .active {
                Color(uiColor:.systemBackground).ignoresSafeArea().overlay { Text("COMPASS").tracking(5) }
            }
        }
        .task {
            if scenePhase == .active { recovery.mark(.foreground) }
            if inbox.wantsVoice { beginVoiceUnlock() }
            else if RememberedDevice.active && !unlocked { await authenticate() }
        }
        .onChange(of:inbox.version) { _,_ in beginVoiceUnlock() }
        .onChange(of:unlocked) { _,value in
            #if !PERSONAL_BUILD
            WristQuestions.setUnlocked(value)
            #endif
        }
        .environmentObject(backend)
        .environmentObject(voice)
        .environmentObject(watch)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { recovery.mark(.foreground) }
            if phase == .background {
                showReport = false
                recovery.mark(.background)
                returning = unlocked
                RoutineRefresh.schedule()
                lock()
            } else if phase == .active && inbox.wantsVoice {
                returning = false
                beginVoiceUnlock()
            } else if phase == .active && returning {
                returning = false
                if RememberedDevice.active { Task { await authenticate() } }
            }
        }
    }

    private var unlockView: some View {
        GeometryReader { proxy in
            ScrollView {
                unlockContent
                    .frame(maxWidth:480)
                    .padding(24)
                    .frame(maxWidth:.infinity,minHeight:proxy.size.height)
            }
        }
        .background { CompassSky() }
    }

    private var unlockContent: some View {
        VStack(spacing: 22) {
            Image(systemName: "location.north.circle")
                .accessibilityHidden(true)
                .font(.system(size: 58, weight: .ultraLight))
                .foregroundStyle(Atlas.accent)
            Text("COMPASS")
                .font(.system(.title,design:.rounded,weight:.medium))
                .tracking(4).lineLimit(1).minimumScaleFactor(0.45)
                .accessibilityAddTraits(.isHeader)
            Text(status).font(.callout).foregroundStyle(Atlas.muted)
            Button {
                Task { await authenticate() }
            } label: {
                Label(authenticating ? "Authenticating…" : "Unlock Compass", systemImage: "faceid")
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
            }
            .compassAction()
            .tint(Atlas.accent)
            .foregroundStyle(.white)
            .disabled(authenticating)
        }
        .multilineTextAlignment(.center)
    }

    @MainActor
    private func beginVoiceUnlock() {
        guard scenePhase == .active, inbox.wantsVoice, !unlocked, attemptedVoice != inbox.version else { return }
        attemptedVoice = inbox.version
        Task { await authenticate() }
    }

    private func authenticate() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false; if !unlocked { inbox.cancelVoice() } }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            status = "Set an iPhone passcode to protect Compass."
            return
        }
        do {
            unlocked = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock your personal Compass"
            )
            status = unlocked ? "Unlocked" : "Authentication required."
        } catch {
            status = "Unlock was cancelled. Try again."
        }
    }

    private func flush() {
        do {
            if context.hasChanges { try context.save() }
            saveFailure = false
        } catch { recovery.mark(.saveFailed); saveFailure = true }
    }

    private func lock() {
        flush()
        inbox.cancelVoice()
        voice.stop()
        #if !PERSONAL_BUILD
        watch.stopApproval()
        #endif
        unlocked = false
        status = "Compass locked."
    }
}

private struct NativeCompassTabView: View {
    @ObservedObject private var alerts = AlertHub.shared
    @ObservedObject private var layouts = StudioStore.shared
    @AppStorage("recovery.pause.effects") private var safeAppearance = false
    @EnvironmentObject private var linkedAPI:CompassBackend
    @EnvironmentObject private var wrist:CompassWatchBridge
    let onLock: () -> Void

    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @StateObject private var companion = LivingFriday()
    @AppStorage("home.activeTab") private var tab = 0
    @State private var routineError = ""
    @State private var alertRevision = UUID()
    @AppStorage("recovery.pause.automation") private var paused = false
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("compass.shortcut") private var shortcut = -1

    var body: some View {
        AssistantScreen { conversation in
            AnyView(
                TabView(selection:$tab) {
                    ForEach(safeAppearance ? [0,1,2,3,4] : layouts.current.tabs,id:\.self) { index in
                        switch index {
                        case 0: HomeScreen(tab:$tab).studioScope("Home").tabItem { Label("Home", systemImage: "square.grid.2x2") }.tag(0)
                        case 1: PlannerScreen().studioScope("Planner").tabItem { Label("Planner", systemImage: "calendar") }.tag(1)
                        case 2: FridayHome(conversation:conversation).studioScope("Assistant").tabItem { Label("Assistant", systemImage: "sparkles") }.tag(2)
                        case 3: MoreScreen().studioScope("More").tabItem { Label("More", systemImage: "square.grid.3x3") }.tag(3)
                        case 4: SettingsScreen(onLock: onLock).studioScope("Settings").tabItem { Label("Settings", systemImage: "gearshape") }.tag(4)
                        default:EmptyView()
                        }
                    }
                }
                .modifier(FridayAccess(tab:$tab))
            )
        }
        .modifier(VerificationHost())
        .modifier(MissionHost())
        .environmentObject(companion)
        .studioRoot()
        .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { notice in
            guard let saved = notice.object as? ModelContext, saved.container === db.container else { return }
            Stability.shared.mark(.save)
            if !paused && phase == .active && alerts.background { alertRevision = UUID() }
        }
        .task(id:alertRevision) {
            guard !paused && phase == .active && alerts.background else { return }
            do { try await Task.sleep(for:.milliseconds(500)) } catch { return }
            guard !Task.isCancelled,Stability.Service.automation.enabled,UIApplication.shared.applicationState == .active else { return }
            await alerts.refresh()
        }
        .orbitSheet(isPresented:$alerts.openDashboard) {
            NavigationStack {
                Group {
                    if let route = alerts.destination, let entry = WorkspaceEntry.all.first(where:{ $0.id == route }) { entry.screen }
                    else { NativeAlerts() }
                }.toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { alerts.openDashboard = false } } }
            }
        }
        .environment(\.orbitSession,companion)
        .transaction { if !Stability.Service.effects.enabled { $0.disablesAnimations = true } }
        .animation(reduce || !motion ? nil : .easeOut(duration:0.22),value:tab)
        .onChange(of:shortcut,initial:true) { _, value in
            if (0...4).contains(value) { tab = value; shortcut = -1; if value == 2 { companion.open() } }
        }
        .task(id:phase == .active && !paused) {
            guard phase == .active, Stability.Service.automation.enabled else { return }
            while !Task.isCancelled && Stability.Service.automation.enabled {
                Stability.shared.mark(.automation)
                await alerts.refresh()
                guard !Task.isCancelled,Stability.Service.automation.enabled else { return }
                RecoveryRotation.check(db.container)
                WorkflowRecovery.shared.process(db,watch:wrist)
                let recovery = WorkflowRecovery.shared
                routineError = recovery.notice.isEmpty ? (recovery.delays.isEmpty ? "" : "Review pending workflows in Settings → Workflow recovery.") : recovery.notice
                await VitalMonitor.check(db.container,background:false)
                guard !Task.isCancelled,Stability.Service.automation.enabled else { return }
                await FridayReplyMonitor.shared.check(db.container,api:linkedAPI)
                guard !Task.isCancelled,Stability.Service.automation.enabled else { return }
                #if !PERSONAL_BUILD
                await WatchWorkoutSync.refresh(db.container)
                guard !Task.isCancelled,Stability.Service.automation.enabled else { return }
                #endif
                do { try await VitalAlerts.check(db.container) }
                catch { routineError = "Budget alert check will retry. " + error.localizedDescription }
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
            }
        }
        .onChange(of:routineError) { _,error in
            if !error.isEmpty { companion.react(.warning) }
        }
        .safeAreaInset(edge:.top) { if !routineError.isEmpty { Text(routineError).font(.caption) } }
    }
}

private struct HomeActivityLink:View {
    @ObservedObject private var missions = MissionEngine.shared
    var body:some View {
        NavigationLink {
            if let entry = WorkspaceEntry.all.first(where:{$0.id == 68}) { entry.screen }
        } label: {
            HStack {
                Label("Activity",systemImage:"waveform.path.ecg").font(.headline)
                Spacer()
                if missions.loaded {
                    let review = missions.book.jobs.lazy.filter { $0.state == .approval || $0.state == .failed || $0.state == .blocked }.count
                    if review>0 { Text("Review \(review)").font(.subheadline) }
                    else if missions.reading != nil { Text("Reading").font(.subheadline) }
                }
                Image(systemName:"chevron.forward").font(.caption).accessibilityHidden(true)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.accessibilityIdentifier("home.activity").fridayLens(.control)
    }
}

struct HomeScreen: View {
    @Binding var tab: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("home.focus") private var focus = true
    @AppStorage("home.direction") private var direction = true
    @AppStorage("home.totals") private var totals = true
    @AppStorage("home.money") private var money = false
    @AppStorage("home.wellness") private var wellness = false
    @AppStorage("home.first") private var wellnessFirst = false
    @AppStorage("home.shortcuts") private var shortcuts = true
    @State private var editToday:CompassTask?
    @AppStorage("home.focus.expanded") private var focusExpanded = true
    private var today: [CompassTask] { tasks.filter { Calendar.current.isDateInToday($0.dueDate) } }
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var profile: [CompassMemory]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    private var openTasks: [CompassTask] { tasks.filter { !$0.isComplete } }

    @ObservedObject private var liveLayout = StudioStore.shared
    @Environment(\.studio) private var style
    @AppStorage("recovery.pause.effects") private var defaultLayout = false
    private var board:StudioBoard {
        defaultLayout ? StudioBoard(title:"Home",cards:StudioBoard.original) : liveLayout.current.board
    }
    @ViewBuilder private func dashboard(_ card:StudioCard) -> some View {
        switch card {
        case .day:
            Button { tab = 1 } label: {
                DayCompass(done:today.filter(\.isComplete).count,total:today.count)
            }.buttonStyle(.plain).fridayLens(.control)
        case .friday:
            Button { tab = 2 } label: {
                HStack {
                    FridayWave(live:true).frame(width:52,height:28).background(Color.black,in:Capsule()).accessibilityHidden(true)
                    Text("Talk to Friday").font(.headline)
                    Spacer()
                    if !typeSize.isAccessibilitySize { Image(systemName:"arrow.up.right").accessibilityHidden(true) }
                }.padding(16).foregroundStyle(.primary)
                    .compassCard(20,refract:true).fridayLens()
                    .multilineTextAlignment(.leading)
            }.fridayLens(.control)
        case .summaries:
            if money || wellness { DailyDashboard(money:money,health:wellness,healthFirst:wellnessFirst) }
        case .links:
            if shortcuts {
                NavigationLink { NativeDailyBriefingScreen() } label: {
                    Label("Daily briefing",systemImage:"sun.horizon").frame(maxWidth:.infinity,alignment:.leading).padding().compassCard()
                }
                NavigationLink { CompassShowcase() } label: {
                    Label("Day in focus",systemImage:"circle.hexagongrid").font(.headline)
                }
                NavigationLink { NativeAlerts() } label: { Label("Focus and alerts",systemImage:"bell.badge") }
                quickLinks
            }
        case .totals:
            if totals {
                NavigationLink { WorkloadDesk() } label: {
                    Label("Workload by date",systemImage:"chart.bar.xaxis").font(.headline)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(14)
                        .compassCard(16).fridayLens()
                }.tint(Atlas.accent)
                NavigationLink { TrendsDashboard() } label: {
                    Label("Explore daily trends", systemImage:"chart.xyaxis.line").font(.headline)
                        .frame(maxWidth:.infinity, alignment:.leading).padding(14)
                        .compassCard(16).fridayLens()
                }.tint(Atlas.accent)
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing:12)) : AnyLayout(HStackLayout(spacing:12))
                layout {
                    NavigationLink { TasksScreen() } label: { MetricCard(title:"TO DO",value:String(openTasks.count),symbol:"checkmark.circle") }
                    NavigationLink { GoalsScreen() } label: { MetricCard(title:"GOALS",value:String(goals.filter { !$0.isComplete }.count),symbol:"scope") }
                }.buttonStyle(.plain)
            }
        case .focus:
            if focus {
                DailySuggestion()
                LifePulseLink()
            VStack(alignment: .leading, spacing: 12) {
                DisclosureGroup(isExpanded:$focusExpanded) {
                if openTasks.isEmpty {
                    EmptyPanel(symbol: "sun.max", title: "Clear runway", detail: "Add a task in Planner or Tasks to give today some direction.")
                } else {
                    ForEach(Array(openTasks.prefix(4))) { task in
                        Button { editToday = task } label: {
                        HStack(spacing: 12) {
                            Image(systemName: task.dueDate < Date.now ? "clock.badge.exclamationmark" : "circle")
                                .foregroundStyle(.secondary).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(task.title)
                                Text((task.dueDate < Date.now ? "Overdue · " : "") + task.dueDate.formatted(date:.abbreviated,time:.shortened))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical,9).frame(minHeight:44).contentShape(Rectangle()).fridayLens(.deadline)
                        }.buttonStyle(.plain).accessibilityHint("Edit this task")
                    }
                    NavigationLink("All tasks") { TasksScreen() }.frame(minHeight:44)
                }
                } label: {
                    Label("Today's focus",systemImage:"checklist").font(.headline).frame(minHeight:44)
                }.padding(.horizontal,14).compassCard()
            }
            }
        case .goals:
            if direction {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeading(title: "Your direction", subtitle: "Keep the bigger picture visible")
                if let goal = goals.first(where: { !$0.isComplete }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(goal.title).font(.headline)
                        if !goal.detail.isEmpty {
                            Text(goal.detail).font(.subheadline).foregroundStyle(Atlas.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).compassCard(16).fridayLens()
                } else {
                    EmptyPanel(symbol: "scope", title: "Set a direction", detail: "Add a goal to keep your priorities visible.")
                }
            }
            }
        case .trends: TaskWeekChart(tasks:openTasks)
        case .shortcuts:
            if board.links.isEmpty { NavigationLink("Choose dock destinations") { AppearanceStudio() } }
            else { StudioDock(routes:board.links) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: style.compact ? 10 : style.spacing + 6) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                            .font(.caption.weight(.medium)).tracking(2).foregroundStyle(Atlas.accent)
                        Text(greeting).font(.largeTitle.weight(.semibold)).fontDesign(.rounded)
                            .accessibilityAddTraits(.isHeader)
                        HomeActivityLink()
                        DisclosureGroup("Setup and preferences") {
                            VStack(alignment:.leading,spacing:0) {
                                NavigationLink("Appearance Studio") { AppearanceStudio() }.frame(minHeight:44)
                                NavigationLink("Friday Life Setup") { LifeSetup() }.frame(minHeight:44)
                                VerificationHomeLink().frame(minHeight:44)
                                NavigationLink { ProfileInterview() } label: {
                                    Text(name == nil ? "Personalize your day" : "Edit profile").frame(minHeight:44)
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }.frame(minHeight:44)
                    }.fridayLens()
                    if !board.steps.isEmpty { StudioBriefing(steps:board.steps) }
                    ForEach(board.cards,id:\.self) { card in
                        dashboard(card)
                            .padding(.vertical,board.expanded.contains(card) ? 14 : 0)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                    Menu {
                        Toggle("Financial summary",isOn:$money)
                        Toggle("Health summary",isOn:$wellness)
                        if money && wellness { Toggle("Health before finances",isOn:$wellnessFirst) }
                        Toggle("Quick links",isOn:$shortcuts)
                        Toggle("Totals",isOn:$totals)
                        Toggle("Focus",isOn:$focus)
                        Toggle("Goals",isOn:$direction)
                    } label: { Label("Customize Home",systemImage:"slider.horizontal.3") }
                }
                .padding(20).frame(maxWidth:760)
            }
            .background { CompassSky() }
            .toolbar(.hidden, for: .navigationBar)
            .scrollDismissesKeyboard(.interactively)
            .orbitSheet(item:$editToday) { AddTaskSheet(original:$0) }
            .onAppear {
                let activeGoals = goals.filter { !$0.isComplete }.count
                #if !PERSONAL_BUILD
                watchBridgeSend(open: openTasks.count, goals: activeGoals)
                CompassWidgetSnapshot.update(openTasks: openTasks.count, goals: activeGoals)
                #endif
            }
        }
    }

    @EnvironmentObject private var watchBridge: CompassWatchBridge

    private func watchBridgeSend(open: Int, goals: Int) {
        watchBridge.sendSummary(openTasks: open, goals: goals)
    }

    private var quickLinks: some View {
        LazyVGrid(columns:[GridItem(.adaptive(minimum:typeSize.isAccessibilitySize ? 260 : 128),spacing:10)],spacing:10) {
            NavigationLink { ToolLibrary() } label: { quickLink("Tools","wrench.and.screwdriver") }
            NavigationLink { NativeMemoryScreen() } label: { quickLink("Memory","brain") }
            NavigationLink { NativeFinanceScreen() } label: { quickLink("Money","banknote") }
            NavigationLink { RoutineDesk() } label: { quickLink("Routines","repeat") }
            NavigationLink { NativeStudio() } label: { quickLink("Studio","pencil.and.outline") }
            NavigationLink { WeeklyInsights() } label: { quickLink("Insights","chart.bar") }
        }.buttonStyle(.plain)
    }

    private func quickLink(_ title:String, _ symbol:String) -> some View {
        Label(title,systemImage:symbol).font(.subheadline.weight(.medium))
            .multilineTextAlignment(.leading).foregroundStyle(Atlas.accent)
            .padding(.horizontal,10).padding(.vertical,6)
            .frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
            .compassCard(14).fridayLens()
    }

    private var name:String? {
        profile.first(where:{ $0.title == ProfileInterview.name && MemoryPolicy.permitted($0.id) })?.content
    }
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        let period = hour < 12 ? "morning" : hour < 17 ? "afternoon" : "evening"
        return "Good " + period + (name.map { ", " + $0 } ?? "") + "."
    }
}

struct PlannerScreen: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Environment(\.modelContext) private var modelContext
    @State private var showingAdd = false
    @State private var removing:UUID?
    @State private var removed:TaskRemoval?
    @AppStorage("planner.period") private var period = 0
    @State private var chosenDay: Date?
    @State private var failure = ""
    private var visible: [CompassTask] {
        tasks.filter { item in
            if let chosenDay { return Calendar.current.isDate(item.dueDate,inSameDayAs:chosenDay) }
            switch period {
            case 1: return Calendar.current.isDateInToday(item.dueDate)
            case 2: return Calendar.current.isDateInTomorrow(item.dueDate)
            case 3: return !item.isComplete && item.dueDate < Date()
            default: return true
            }
        }
    }

    var body: some View {
        NavigationStack {
            CompassList {
                WeekRail(tasks:tasks, day:$chosenDay).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if let chosenDay {
                    Button(chosenDay.formatted(date:.long,time:.omitted) + " · Clear filter") { self.chosenDay = nil }
                } else {
                Picker("Show", selection: $period) {
                    Text("All").tag(0)
                    Text("Today").tag(1)
                    Text("Tomorrow").tag(2)
                    Text("Overdue").tag(3)
                }.pickerStyle(.menu)
                }
                NavigationLink("Focus and alerts") { NativeAlerts() }
                NavigationLink("Week and month planner") { MonthPlan() }
                NavigationLink("Review priorities and progress") { LifePulseDesk() }
                NavigationLink("Plan around calendar events") { AdaptivePlanner() }
                NavigationLink("Apple Calendar") { NativeCalendarScreen() }
                NavigationLink("Reminders") { NativeReminderScreen() }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
                Section("Timeline") {
                    if visible.isEmpty {
                        ContentUnavailableView("Nothing scheduled", systemImage: "calendar", description: Text("Add a task to start planning."))
                    }
                    if let removed {
                        Button("Undo deletion of "+removed.title) {
                            do { try removed.restore(in:modelContext.container); self.removed = nil; failure = "" }
                            catch { failure = error.localizedDescription }
                        }
                    }
                    ForEach(visible) { item in
                        TaskRow(task:item).swipeActions(edge:.trailing,allowsFullSwipe:false) {
                            Button("Delete",role:.destructive) { removing = item.id }
                        }
                    }
                }
            }

            .confirmationDialog("Delete task and plan?",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } }),titleVisibility:.visible,presenting:removing) { id in
                Button("Delete",role:.destructive) {
                    do { removed = try TaskRemoval.delete(id,in:modelContext.container); failure = "" }
                    catch { failure = error.localizedDescription }
                }
            }
            .pageIdentity("PlannerScreen").navigationTitle("Planner")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus").accessibilityLabel("Add task") } } }
            .orbitSheet(isPresented: $showingAdd) { AddTaskSheet(tomorrow: period == 2, selectedDate:chosenDay) }
        }
    }
}

struct TasksScreen: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @State private var showingAdd = false

    @Environment(\.modelContext) private var db
    @Query private var plans:[TaskPlan]
    @State private var deleting:UUID?
    @State private var removed:TaskRemoval?
    @State private var issue = ""
    @State private var configuring:CompassTask?
    @AppStorage("tasks.priorityOrder") private var priorityOrder = false
    @AppStorage("tasks.horizon") private var horizon = 0
    @State private var search = ""
    private var shown:[CompassTask] {
        let rank = Dictionary(plans.map { ($0.taskID,$0.priority) },uniquingKeysWith:{ a,_ in a })
        let filtered = tasks.filter { task in
            guard search.isEmpty || task.title.localizedCaseInsensitiveContains(search) else { return false }
            switch horizon {
            case 1: return !task.isComplete && Calendar.current.isDateInToday(task.dueDate)
            case 2: return !task.isComplete && task.dueDate < Date()
            case 3: return task.isComplete
            default: return true
            }
        }
        guard priorityOrder else { return filtered }
        return filtered.sorted { (rank[$0.id] ?? 1) > (rank[$1.id] ?? 1) }
    }
    private func row(_ task:CompassTask) -> some View {
        let plan = plans.first { $0.taskID == task.id }
        return VStack(alignment:.leading) {
            TaskRow(task:task)
            HStack {
                Button { configuring = task } label: {
                    Label(plan?.priority == 2 ? "High priority" : plan?.priority == 0 ? "Low priority" : "Normal priority",systemImage:"flag")
                }.buttonStyle(.borderless)
                if plan?.repeatDays != nil && plan?.repeatDays != 0 { Image(systemName:"repeat").accessibilityLabel("Recurring") }
                if !task.isComplete && task.dueDate < Date() { Text("Overdue").foregroundStyle(.red) }
                Spacer()
                Button(role:.destructive) { deleting = task.id } label: { Image(systemName:"trash").accessibilityLabel("Delete task") }.buttonStyle(.borderless)
            }.font(.callout)
        }.swipeActions(edge:.trailing,allowsFullSwipe:false) {
            Button("Delete",role:.destructive) { deleting = task.id }
        }
    }
    var body: some View {
        NavigationStack {
            CompassList {
                NavigationLink("Review priorities and progress") { LifePulseDesk() }
                if let removed {
                    Button("Undo deletion of "+removed.title) {
                        do { try removed.restore(in:db.container); self.removed = nil; issue = "" }
                        catch { issue = error.localizedDescription }
                    }
                }
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                Toggle("Highest priority first",isOn:$priorityOrder)
                Picker("Due dates",selection:$horizon) {
                    Text("All").tag(0)
                    Text("Today").tag(1)
                    Text("Late").tag(2)
                    Text("Done").tag(3)
                }.pickerStyle(.segmented)
                if shown.isEmpty {
                    ContentUnavailableView("No matching tasks",systemImage:"checklist",description:Text("Switch to All or add a task."))
                } else {
                    if horizon != 3 {
                        Section("Open") {
                            ForEach(shown.filter { !$0.isComplete }) { row($0) }
                        }
                    }
                    if horizon == 0 || horizon == 3 {
                        Section("Completed") {
                            ForEach(shown.filter(\.isComplete)) { row($0) }
                        }
                    }
                }
            }.searchable(text:$search,prompt:"Find a task")

            .orbitSheet(item:$configuring) { task in NavigationStack { TaskPlanEditor(task:task,plan:plans.first { $0.taskID == task.id }) } }
            .confirmationDialog("Delete this task and its plan?",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } }),titleVisibility:.visible,presenting:deleting) { id in
                Button("Delete",role:.destructive) {
                    do { removed = try TaskRemoval.delete(id,in:db.container); issue = "" }
                    catch { issue = error.localizedDescription }
                }
            } message: { _ in Text("You can undo the last deletion while this page stays open. Calendar events are separate.") }
            .pageIdentity("TasksScreen").navigationTitle("Tasks")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus").accessibilityLabel("Add task") } } }
            .orbitSheet(isPresented: $showingAdd) { AddTaskSheet() }
        }
    }
}

private struct TaskRow: View {
    @Bindable var task: CompassTask
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var failed = false
    @State private var failureMessage = ""
    var body: some View {
        Button {
            do { try TaskProgress.toggle(task, context: context) }
            catch { failureMessage = error.localizedDescription; failed = true }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isComplete ? Atlas.accent : Atlas.muted)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).foregroundStyle(task.isComplete ? Atlas.muted : .primary).strikethrough(task.isComplete)
                    Text(task.dueDate.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(Atlas.muted)
                }
                Spacer()
            }.fridayLens()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(task.title + ", due " + task.dueDate.formatted(date:.abbreviated,time:.shortened))
        .accessibilityValue(task.isComplete ? "Completed" : "Open")
        .accessibilityHint(task.isComplete ? "Marks this task open" : "Marks this task complete")
        .accessibilityAction(named: Text("Edit task")) { editing = true }
        .swipeActions(edge: .leading) {
            Button("Edit") { editing = true }.tint(.blue)
        }
        .orbitSheet(isPresented: $editing) { AddTaskSheet(original: task) }
        .alert("Could not save the task", isPresented: $failed) { Button("OK") {} } message: { Text(failureMessage) }
    }
}

struct AddTaskSheet: View {
    var original: CompassTask? = nil
    var tomorrow = false
    var selectedDate: Date? = nil
    @State private var failure = ""
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var dueDate = Date.now
    @State private var priority = 1
    @State private var interval = 0
    @State private var prerequisites = Set<UUID>()
    @Query(sort: \CompassTask.dueDate) private var candidates:[CompassTask]
    @State private var initialized = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    LifeFill(field:"priority",target:$title)
                    TextField("What needs doing?", text:$title,axis:.vertical)
                        .guideField("What needs doing?",empty:title.isEmpty).font(.title2.bold())
                    HStack {
                        Button("In an hour") { dueDate = Date.now.addingTimeInterval(3600) }
                        Button("Tomorrow") { dueDate = Calendar.current.date(byAdding:.day,value:1,to:Date.now) ?? dueDate }
                    }.buttonStyle(.bordered)
                    DatePicker("Due date",selection:$dueDate).datePickerStyle(.graphical)
                        .padding(8).compassCard()
                    Label(dueDate.formatted(),systemImage:"clock").fridayLens(.deadline)
                    if original == nil {
                        Picker("Priority",selection:$priority) { Text("Low").tag(0); Text("Normal").tag(1); Text("High").tag(2) }.pickerStyle(.segmented)
                        Picker("Repeat",selection:$interval) {
                            Text("Never").tag(0); Text("Daily").tag(1); Text("Weekly").tag(7)
                            Text("Monthly").tag(TaskCadence.monthly)
                            Text("Custom").tag([0,1,7,-1].contains(interval) ? 2 : interval)
                        }
                        if interval > 0 { Stepper("Every \(interval) days",value:$interval,in:1...366) }
                        DisclosureGroup("Finish first • \(prerequisites.count)") {
                            if !prerequisites.isEmpty { Button("Clear prerequisites") { prerequisites = [] } }
                            ForEach(candidates.filter { !$0.isComplete }) { item in
                                Toggle(item.title,isOn:Binding(get:{ prerequisites.contains(item.id) },set:{ on in
                                    if on { prerequisites.insert(item.id) } else { prerequisites.remove(item.id) }
                                }))
                            }
                        }
                    }
                    if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
                }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
             .onAppear {
                guard !initialized else { return }; initialized = true
                if let original { title = original.title; dueDate = original.dueDate }
                else if let selectedDate { dueDate = Calendar.current.date(bySettingHour:9,minute:0,second:0,of:selectedDate) ?? selectedDate }
                else if tomorrow { dueDate = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now }
            }
            .modifier(RememberEntry(key:"new-task",active:original == nil,value:Binding(get:{
                SavedEntry(name:title,details:"",date:dueDate,category:String(priority),frequency:String(interval),inputs:prerequisites.map(\.uuidString).sorted())
            },set:{ saved in
                title = saved.name
                dueDate = saved.date ?? dueDate
                priority = min(2,max(0,Int(saved.category ?? "") ?? 1))
                interval = min(366,max(-1,Int(saved.frequency ?? "") ?? 0))
                prerequisites = Set((saved.inputs ?? []).compactMap(UUID.init(uuidString:)))
            })))
            .pageIdentity("AddTaskSheet").navigationTitle(original == nil ? "New task" : "Edit task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { title = ""; prerequisites = []; dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        if let original {
                            original.title = clean
                            original.dueDate = dueDate
                            original.updatedAt = .now
                        } else {
                            let task = CompassTask(title:clean,dueDate:dueDate)
                            let links = candidates.filter { prerequisites.contains($0.id) }.map(\.id)
                            guard links.count == prerequisites.count else { failure = "A prerequisite changed. Review your selection."; return }
                            let plan = TaskPlan(taskID:task.id,priority:priority,repeatDays:interval)
                            plan.prerequisiteID = links.first
                            plan.additionalPrerequisites = Array(links.dropFirst())
                            modelContext.insert(task)
                            modelContext.insert(plan)
                        }
                        do { try modelContext.save(); title = ""; prerequisites = []; dismiss() }
                        catch { modelContext.rollback(); failure = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }

    }
}

struct GoalsScreen: View {
    @State private var deleting:UUID?
    @State private var issue = ""
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    @Environment(\.modelContext) private var modelContext
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            CompassList {
                NavigationLink("Review priorities and progress") { LifePulseDesk() }
                NavigationLink("Measurements, milestones and progress history") { GoalDesk() }
                if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                if goals.isEmpty {
                    ContentUnavailableView("No goals yet", systemImage: "scope", description: Text("Add one outcome you want to move toward."))
                }
                if !goals.isEmpty {
                    let completed = goals.filter(\.isComplete).count
                    HStack(spacing:20) {
                        Gauge(value:Double(completed),in:0...Double(max(goals.count,1))) {
                            Text("Done")
                        } currentValueLabel: { Text(String(completed)) }
                        .gaugeStyle(.accessoryCircularCapacity).tint(.teal)
                        VStack(alignment:.leading) {
                            Text("\(goals.count - completed) active goals").font(.title3.bold())
                            Text("\(completed) of \(goals.count) complete").foregroundStyle(.secondary)
                        }
                    }.padding(.vertical,8).fridayLens()
                }
                ForEach(goals) { goal in
                    Button {
                        goal.isComplete.toggle()
                        goal.updatedAt = .now
                        do { try modelContext.save(); issue = "" }
                        catch { modelContext.rollback(); issue = error.localizedDescription }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: goal.isComplete ? "checkmark.circle.fill" : "circle").foregroundStyle(Atlas.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(goal.title).foregroundStyle(.primary)
                                if !goal.detail.isEmpty {
                                    Text(goal.detail).font(.caption).foregroundStyle(Atlas.muted)
                                }
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge:.trailing,allowsFullSwipe:false) {
                        Button("Delete",role:.destructive) { deleting = goal.id }
                    }
                }
            }
            .confirmationDialog("Delete goal, measurements and progress history?",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } }),titleVisibility:.visible,presenting:deleting) { id in
                Button("Delete goal and keep tasks",role:.destructive) {
                    do {
                        let tx = ModelContext(modelContext.container)
                        let matches = try tx.fetch(FetchDescriptor<CompassGoal>(predicate:#Predicate { $0.id == id }))
                        guard matches.count == 1,let item = matches.first else { issue = "Goal changed. Check storage integrity."; return }
                        for plan in try tx.fetch(FetchDescriptor<TaskPlan>()) where plan.goalID == id { plan.goalID = nil }
                        for metric in try tx.fetch(FetchDescriptor<GoalMetric>()) where metric.goalID == id { tx.delete(metric) }
                        let key = "goal-progress:"+id.uuidString
                        for row in try tx.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key && $0.category == "Goal progress" })) { tx.delete(row) }
                        tx.delete(item)
                        try tx.save()
                        issue = ""
                    } catch { issue = error.localizedDescription }
                }
            }
            .pageIdentity("GoalsScreen").navigationTitle("Goals")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus").accessibilityLabel("Add goal") } } }
            .orbitSheet(isPresented: $showingAdd) { AddGoalSheet() }
        }
    }
}

struct AddGoalSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var detail = ""
    @State private var saveError = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    if !saveError.isEmpty { Text(saveError).foregroundStyle(.red) }
                    Label("Outcome",systemImage:"scope").font(.headline)
                    LifeFill(field:"goal",target:$title)
                    TextField("Goal",text:$title,axis:.vertical).guideField("Goal",empty:title.isEmpty)
                        .font(.title.bold()).padding().compassCard(18,refract:true)
                    TextField("Why does this matter?",text:$detail,axis:.vertical)
                        .lineLimit(4...12).padding().compassCard()
                    if !title.isEmpty {
                        Label(title,systemImage:"flag.checkered").font(.headline).fridayLens()
                        Text(detail).foregroundStyle(.secondary)
                        ShareLink(item:title + "\n" + detail)
                    }
                }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
            .modifier(RememberEntry(key:"new-goal",active:true,value:Binding(get:{
                SavedEntry(name:title,details:detail)
            },set:{ saved in title = saved.name; detail = saved.details })))
            .pageIdentity("AddGoalSheet").navigationTitle("New goal").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { title = ""; detail = ""; dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        modelContext.insert(CompassGoal(title: clean, detail: detail))
                        do { try modelContext.save(); title = ""; detail = ""; dismiss() }
                        catch { modelContext.rollback(); saveError = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }

    }
}

struct SettingsScreen: View {
    @AppStorage("friday.bar") private var fridayBar = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var version: String {
        let info = Bundle.main.infoDictionary
        let release = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return release + " • " + build
    }
    @AppStorage("compass.motion") private var motion = true
    let onLock: () -> Void
    var body: some View {
        NavigationStack {
            CompassList {
                Section("Friday") {
                    HStack {
                        Text("Show Living Intelligence").accessibilityHidden(true)
                        Spacer()
                        FridayVisibilitySwitch(enabled:$fridayBar).fixedSize()
                    }.accessibilityElement(children:.contain)
                    NavigationLink("Friday Life Setup") { LifeSetup() }
                    NavigationLink("Startup & Verification") { VerificationCenter() }.accessibilityIdentifier("verification.open")
                    NavigationLink("Living Intelligence settings") { FridayPreferences() }
                        .accessibilityIdentifier("friday.preferences")
                    NavigationLink("Mission Control") { AgentDesk() }.accessibilityIdentifier("crew.open")
                }
                GlassPreferences()
                NavigationLink("Appearance Studio and Live Editor") { AppearanceStudio() }
                Section("Privacy") {
                    NavigationLink("Remembered access and drafts") { RememberedAccess() }
                    RememberDevicePanel()
                    NavigationLink("Workflow recovery") { WorkflowRecoveryDesk() }
                    NavigationLink("Permissions and diagnostics") { PermissionDesk() }
                    Label("Protected by Face ID or device passcode", systemImage: "faceid").fridayLens()
                    Text("Tasks and goals are stored on this device. You can enable encrypted sync in Connections.")
                        .font(.footnote).foregroundStyle(Atlas.muted)
                }
                Section("Connections") {
                    NavigationLink("Connection Command Center") { ConnectionCommandCenter() }
                    NativeSettingsLinks()
                }
                Section("App") {
                    NavigationLink("Start Friday outside Compass") { FridayLaunchSettings() }
                    NavigationLink("Apple Watch options") { PersonalAppleDesk() }
                    NavigationLink("Friday action permissions") { FridayAutonomyDesk() }
                    NavigationLink("Friday commands and source code") { FridayCodeDesk() }
                    NavigationLink("Focus and alerts") { NativeAlerts() }
                    Toggle(isOn:$motion) {
                        HStack {
                            Text("App animations")
                            FridayWave().frame(width:50,height:26)
                        }
                    }.disabled(reduce)
                    if reduce { Text("Reduce Motion is enabled in iOS. App animations are paused.").font(.footnote) }
                    LabeledContent("Version", value: version)
                    LabeledContent("Browser dependency", value: "None")
                    LabeledContent("Storage", value: "Local with optional sync")
                }
                Section {
                    Button(role: .destructive, action: onLock) {
                        Label("Lock Compass", systemImage: "lock.fill")
                    }
                }
            }

            .pageIdentity("SettingsScreen").navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) {
                    Button(fridayBar ? "Hide Friday" : "Show Friday") { fridayBar.toggle() }
                        .accessibilityIdentifier("friday.visibility").id(fridayBar)
                }
            }
        }
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Atlas.accent)
            Text(value).font(.system(.title,design:.rounded,weight:.semibold)).monospacedDigit()
            Text(title).font(.caption.weight(.medium)).tracking(1.5).foregroundStyle(Atlas.muted)
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).compassCard(16).fridayLens()
    }
}

private struct SectionHeading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader).fridayLens()
            Text(subtitle).font(.caption).foregroundStyle(Atlas.muted).fridayLens()
        }
    }
}

private struct EmptyPanel: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Atlas.accent)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(Atlas.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).compassCard(16).fridayLens()
    }
}
