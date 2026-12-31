import SwiftUI

struct GuideIsland:View {
    @ObservedObject private var store = VerificationStore.shared
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Button { expanded.toggle() } label: {
                    Label(store.step?.title ?? "Guidance",systemImage:expanded ? "chevron.up" : "chevron.down")
                        .lineLimit(1).frame(minHeight:44)
                }.buttonStyle(.plain)
                Spacer()
                Button("Continue") { store.resumeGuide() }.disabled(store.items.isEmpty)
                    .accessibilityIdentifier("guide.continue")
                Button { store.showing = true } label: { Image(systemName:"list.bullet.clipboard").frame(width:44,height:44) }
                    .accessibilityLabel("Setup and verification")
            }
            if expanded {
                Text(store.liveStatus).bold()
                Text("\(store.pendingGuide.count) queued • \(store.book.guidance?.deferred.count ?? 0) deferred")
                if let step = store.step { Text(step.steps).lineLimit(3) }
                Button("Session options") { store.showing = true }
            }
        }.font(.subheadline).padding(.horizontal).background(.regularMaterial)
        .animation(reduced ? nil : .easeInOut(duration:0.2),value:expanded)
        .onChange(of:store.guideOpen) { _,open in if open { expanded = false } }
    }
}

struct VerificationCenter:View {
    @ObservedObject private var store = VerificationStore.shared
    @State private var mode = GuideMode.all
    @State private var route = WorkspaceEntry.all.first?.id ?? 1
    @State private var minutes = 3
    @State private var selection = Set<String>()
    @State private var search = ""
    var body:some View {
        List {
            Section("Friday’s guide") {
                Text("\(store.pendingGuide.count) queued • \(store.book.guidance?.deferred.count ?? 0) deferred")
                    .accessibilityIdentifier("verification.coverage")
                if let step = store.step { Text(step.title).font(.headline) }
                Button("Continue") { store.resumeGuide() }.disabled(store.items.isEmpty)
                if !store.notice.isEmpty { Text(store.notice) }
                if store.items.isEmpty { Button("Reload checklist") { Task { await store.start() } } }
            }
            Section("Start a new session") {
                Picker("Scope",selection:$mode) { ForEach(GuideMode.allCases,id:\.self) { Text($0.rawValue) } }
                if mode == .workspace {
                    Picker("Workspace",selection:$route) { ForEach(WorkspaceEntry.all) { Text($0.title).tag($0.id) } }
                }
                if mode == .quick { Stepper("Up to \(minutes) min per step",value:$minutes,in:1...30) }
                if mode == .custom {
                    NavigationLink("Choose requirements (\(selection.count))") {
                        List(store.items.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.id.contains(search) }) { item in
                            Button {
                                if !selection.insert(item.id).inserted { selection.remove(item.id) }
                            } label: {
                                Label(item.title,systemImage:selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                Text(item.id).font(.caption)
                            }
                        }.searchable(text:$search)
                    }
                }
                Button("Start • "+mode.rawValue) { store.beginGuide(mode,route:route,selection:selection,minutes:minutes) }
                    .disabled(store.items.isEmpty || (mode == .custom && selection.isEmpty))
                Text("A new session replaces the queue and previous-step history. Saved answers and verification results stay on this device.").font(.caption)
            }
            Section("Advanced") {
                NavigationLink("Technical checklist, history and reports") { TechnicalVerification() }
                NavigationLink("Generate Codex repair directive") { VerificationExport(items:store.items,book:store.book,directive:true) }
                NavigationLink("Crash and stability") { StabilityDesk() }
                NavigationLink("Connections") { ConnectionCommandCenter() }
            }
        }.navigationTitle("Startup & Verification").navigationBarTitleDisplayMode(.inline)
        .task { await store.start();store.refreshSetup() }
    }
}

struct GuidedWalkthrough:View {
    @ObservedObject private var store = VerificationStore.shared
    @EnvironmentObject private var voice:CompassVoice
    @State private var expanded = true
    @EnvironmentObject private var friday:LivingFriday
    @State private var speech:Task<Void,Never>?
    @State private var error = ""
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("singularity.sleep") private var sleeping = false
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button { store.moveGuide(.previous) } label: { Image(systemName:"chevron.backward").frame(width:44,height:44) }
                    .accessibilityLabel("Previous step").disabled(store.book.guidance?.trail.isEmpty != false)
                Button { expanded.toggle() } label: {
                    Text(store.step?.title ?? "Session review").lineLimit(2).font(.subheadline.bold())
                }
                Spacer()
                if store.step != nil { Button("Skip") { store.moveGuide(.skip) }.accessibilityIdentifier("guide.skip") }
                Button("Pause") { store.moveGuide(.pause) }.accessibilityIdentifier("guide.pause")
            }.padding(.horizontal,8).background(.regularMaterial)
            if !store.notice.isEmpty { Text(store.notice).font(.caption) }
            if let item = store.step {
                if expanded { instructions(item) }
                NavigationStack {
                    ScrollViewReader { proxy in
                        destination(item).task(id:item.id) {
                            guard item.fieldLine != nil else { return }
                            await Task.yield()
                            if !Task.isCancelled { proxy.scrollTo("guide."+item.id,anchor:.center) }
                        }
                    }
                }
                    .environment(\.guidedTarget,item)
                    .id(item.id+"#"+String(store.book.guidance?.attempts[item.id] ?? 0))
            } else {
                List {
                    Text("No further steps in this queue")
                    Text("\(store.book.guidance?.reviewed.count ?? 0) reviewed • \(store.book.guidance?.deferred.count ?? 0) deferred")
                    Text("Technical coverage and outstanding failures are tracked separately.")
                    if store.book.guidance?.deferred.isEmpty == false { Button("Revisit deferred steps") { store.revisitGuide() } }
                    Button("Exit") { store.moveGuide(.pause) }
                }
            }
        }.interactiveDismissDisabled()
        .onChange(of:store.running) { old,new in
            if !old.isEmpty,new.isEmpty,let item = store.step,item.kind == "Diagnostic" { store.nextGuide(item) }
        }
        .onChange(of:store.step?.id) { _,_ in stop();error = "" }
        .onDisappear { stop();store.persist() }
    }
    private func stop() {
        if speech != nil { speech?.cancel();speech = nil;voice.stop() }
    }
    private func instructions(_ item:VerificationItem) -> some View {
        VStack(alignment:.leading,spacing:4) {
            if !item.id.hasPrefix("life.") {
                ScrollView {
                    Text(item.steps).frame(maxWidth:.infinity,alignment:.leading)
                    Text(item.outcome).bold().frame(maxWidth:.infinity,alignment:.leading)
                }.frame(maxHeight:90)
            }
            HStack {
                Button("Retry") { store.moveGuide(.retry) }.disabled(!store.running.isEmpty)
                Button(speech == nil ? "Read aloud" : "Stop") {
                    if speech != nil { stop();return }
                    speech = Task { @MainActor in
                        defer { speech = nil }
                        do { try await voice.speak(item.title+". "+item.steps) }
                        catch { if !Task.isCancelled { self.error = "Voice unavailable. Follow the text above." } }
                    }
                }.disabled(speech == nil && (muted || sleeping || FridayPersonality.isQuiet || voice.listening || voice.speaking))
                if !item.id.hasPrefix("life.") && !sleeping {
                    Button { friday.compose() } label: { Image(systemName:"sparkles") }
                        .accessibilityLabel("Ask Friday").disabled(friday.busy)
                }
                Spacer()
                if item.setupOnly && !item.id.hasPrefix("life.") {
                    Button("I configured this") { store.saveSetup(item,.ready);store.nextGuide(item) }
                } else if !item.setupOnly {
                    Menu("Record result") {
                        if item.kind != "Diagnostic" && item.kind != "Connection check" {
                            Button("I observed the expected result") { store.nextGuide(item,result:.pass) }
                        }
                        Button("Failed") { store.nextGuide(item,result:.fail) }
                        Button("Blocked") { store.nextGuide(item,result:.blocked) }
                    }
                }
            }.buttonStyle(.bordered)
            if !item.setupOnly {
                TextField("Actual result • omit personal details",text:Binding(get:{store.book.guidance?.comment ?? ""},set:{store.noteGuide($0)}))
                    .textFieldStyle(.roundedBorder)
                if [.fail,.blocked].contains(store.book.verdict(item.id)) {
                    Text("Review access and prerequisites. Retry reopens this step. Skip keeps the result for later.").foregroundStyle(.secondary)
                }
                Text(store.book.verdict(item.id).rawValue+" • "+String(store.pendingGuide.count)+" queued")
            }
            if !error.isEmpty { Text(error) }
        }.font(.footnote).padding(.horizontal).padding(.bottom,6).background(.thinMaterial)
    }
    @ViewBuilder private func destination(_ item:VerificationItem) -> some View {
        if let route = item.route,!WorkspaceEntry.availableIDs.contains(route) {
            ContentUnavailableView("Requires a different build",systemImage:"lock",description:Text("This route is unavailable under the current signing configuration. Record it as blocked or skip."))
        } else if item.id.hasPrefix("life.") {
            LifeSetup(requestedField:String(item.id.dropFirst(5)),onGuidedAnswer:{ store.nextGuide(item,answer:true) })
        } else if let adapter = ConnectionAdapter.allCases.first(where:{item.id == $0.id || item.id.hasPrefix($0.id+".")}) {
            ConnectionDetail(adapter:adapter)
                .onChange(of:store.book.verdict(item.id)) { _,result in
                    if result == .pass { store.nextGuide(item) }
                }
        } else if item.kind == "Agent" || item.kind == "Agent capability" {

            CrewProfile(id:String(item.id.dropFirst(5).prefix(while:{$0 != "."}))).onAppear { MissionEngine.shared.load() }
        } else if ["guided.transfer","guided.placement","guided.standby","guided.gait","guided.asset","guided.briefing","guided.body","guided.face","guided.hair","guided.battery"].contains(item.id) {
            Form { GravityPreview(owner:friday); PresenceControls() }
        } else if ["guided.light","guided.look","guided.material","guided.power"].contains(item.id) {
            CinemaStudio()
        } else if let nested = item.nestedDestination() { nested }
        else if let entry = WorkspaceEntry.all.first(where:{$0.id == item.route}) { entry.screen }
        else if item.kind == "Diagnostic" { StabilityDesk(automatic:true) }
        else if item.kind == "Endurance" || item.kind == "Alert observation" || item.id == "setup.15" { StabilityDesk() }
        else if item.id == "setup.5" { PersonalAppleDesk() }
        else if ["setup.6","setup.7"].contains(item.id) { ConnectionCommandCenter() }
        else if item.id == "setup.8" || item.kind == "Character observation" || item.kind == "Voice" { FridayPreferences() }
        else if item.id == "setup.9" { FridayAutonomyDesk() }
        else if item.id == "setup.10" { NativeAlerts() }
        else if item.id == "setup.11" || item.kind == "Appearance" { AppearanceStudio() }
        else if item.id == "setup.12" { PermissionDesk() }
        else if item.id == "setup.13" { MoreScreen() }
        else { VerificationDetail(item:item) }
    }
}

private struct GuidedTargetKey:EnvironmentKey {
    static let defaultValue:VerificationItem? = nil
}
extension EnvironmentValues {
    var guidedTarget:VerificationItem? {
        get { self[GuidedTargetKey.self] }
        set { self[GuidedTargetKey.self] = newValue }
    }
}
extension VerificationItem {
    var ownerName:String? {
        scene
    }
    @MainActor func nestedDestination() -> AnyView? {
        switch ownerName {
        case "BillReview":return AnyView(BillReview())
        case "FridayFollowUps":return AnyView(FridayFollowUps())
        case "ReviewedLearning":return AnyView(ReviewedLearning())
        case "AppleRemindersSection":return AnyView(List { AppleRemindersSection() })
        case "AddTaskSheet":return AnyView(AddTaskSheet())
        case "AddNativeMemorySheet":return AnyView(AddNativeMemorySheet())
        case "CombinedPlanner":return AnyView(CombinedPlanner())
        case "CreativeTools":return AnyView(CreativeTools())
        case "CreditLog":return AnyView(CreditLog())
        case "GoalDesk":return AnyView(GoalDesk())
        case "GuidedPractice":return AnyView(GuidedPractice())
        case "LocationReminders":return AnyView(LocationReminders())
        case "MessageDesk":return AnyView(MessageDesk())
        case "OfficeDesk":return AnyView(OfficeDesk())
        case "PDFMarkupDesk":return AnyView(PDFMarkupDesk())
        case "PackingTool":return AnyView(PackingTool())
        case "ProgressDesk":return AnyView(ProgressDesk())
        case "ProjectDesk":return AnyView(ProjectDesk())
        case "ResearchDesk":return AnyView(ResearchDesk())
        case "ResearchMonitor":return AnyView(ResearchMonitor())
        case "RoutineDesk":return AnyView(RoutineDesk())
        case "SavedShortcuts":return AnyView(SavedShortcuts())
        case "ServerResearchDesk":return AnyView(ServerResearchDesk())
        case "SpecialistDesk":return AnyView(SpecialistDesk())
        case "VitalBudget":return AnyView(VitalBudget())
        case "VitalHabits":return AnyView(VitalHabits())
        case "VitalMeals":return AnyView(VitalMeals())
        case "VitalTraining":return AnyView(VitalTraining())
        case "BillForm":return AnyView(BillForm())
        case "AddGoalSheet":return AnyView(AddGoalSheet())
        case "SavingScenarios":return AnyView(SavingScenarios())
        case "DebtComparison":return AnyView(DebtComparison())
        case "MealPlanner":return AnyView(MealPlanner())
        case "DecisionReview":return AnyView(DecisionReview())
        case "TravelTool":return AnyView(TravelTool())
        case "AlertSchedule":return AnyView(AlertSchedule())
        case "AlertSeries":return AnyView(AlertSeries())
        case "AlertSourcesPanel":return AnyView(AlertSourcesPanel())
        case "CashOutlook":return AnyView(CashOutlook())
        case "CashPlanner":return AnyView(CashPlanner())
        case "CommandCenterDesk":return AnyView(CommandCenterDesk())
        case "DailyBook":return AnyView(DailyBook())
        case "FinanceReview":return AnyView(FinanceReview())
        case "FridayAutonomyDesk":return AnyView(FridayAutonomyDesk())
        case "FridayCoaching":return AnyView(FridayCoaching())
        case "FridayDayDesk":return AnyView(FridayDayDesk())
        case "FridayDecisionDesk":return AnyView(FridayDecisionDesk())
        case "FridayLaunchSettings":return AnyView(FridayLaunchSettings())
        case "FridayMemoryAudit":return AnyView(FridayMemoryAudit())
        case "FridayMemoryDesk":return AnyView(FridayMemoryDesk())
        case "FridayPreferences":return AnyView(FridayPreferences())
        case "FridayTimeAudit":return AnyView(FridayTimeAudit())
        case "GrowthDesk":return AnyView(GrowthDesk())
        case "HealthCoach":return AnyView(HealthCoach())
        case "MailDesk":return AnyView(MailDesk())
        case "MoneyHistory":return AnyView(MoneyHistory())
        case "MonthlyBudget":return AnyView(MonthlyBudget())
        case "NativeBackendSettingsScreen":return AnyView(NativeBackendSettingsScreen())
        case "NativeDailyBriefingScreen":return AnyView(NativeDailyBriefingScreen())
        case "NativeFinanceScreen":return AnyView(NativeFinanceScreen())
        case "NativeReminderScreen":return AnyView(NativeReminderScreen())
        case "NativeWatchScreen":return AnyView(NativeWatchScreen())
        case "PermissionDesk":return AnyView(PermissionDesk())
        case "PersonalAppleDesk":return AnyView(PersonalAppleDesk())
        case "PracticeDesk":return AnyView(PracticeDesk())
        case "PracticeLab":return AnyView(PracticeLab())
        case "ReviewJournal":return AnyView(ReviewJournal())
        case "SealedNotebook":return AnyView(SealedNotebook())
        case "SportCoach":return AnyView(SportCoach())
        case "StorageAudit":return AnyView(StorageAudit())
        case "TrainingReview":return AnyView(TrainingReview())
        case "TrendsDashboard":return AnyView(TrendsDashboard())
        case "VitalCoach":return AnyView(VitalCoach())
        case "VitalGoals":return AnyView(VitalGoals())
        case "VitalLedger":return AnyView(VitalLedger())
        case "VitalMind":return AnyView(VitalMind())
        case "VitalPause":return AnyView(VitalPause())
        case "VitalSignals":return AnyView(VitalSignals())
        case "VitalityDesk":return AnyView(VitalityDesk())
        case "WeeklyInsights":return AnyView(WeeklyInsights())
        case "WellnessHistory":return AnyView(WellnessHistory())
        case "WorkflowRecoveryDesk":return AnyView(WorkflowRecoveryDesk())
        case "WorkspaceGrid":return AnyView(WorkspaceGrid())
        default:return nil
        }
    }
}
