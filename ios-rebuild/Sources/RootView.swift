import SwiftUI
import LocalAuthentication
import SwiftData

private enum CompassStyle {
    static let gold = Color(red: 0.82, green: 0.68, blue: 0.39)
    static let panel = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let muted = Color.white.opacity(0.58)
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlocked = false
    @State private var authenticating = false
    @State private var status = "Your day, in focus."
    @StateObject private var backend = CompassBackend()
    @StateObject private var voice = CompassVoice()
    @StateObject private var watch = CompassWatchBridge()

    var body: some View {
        Group {
            if unlocked {
                NativeCompassTabView(onLock: lock).modifier(VaultForegroundRetry())
            } else {
                unlockView
            }
        }
        .privacySensitive()
        .overlay {
            if unlocked && scenePhase != .active {
                Color.black.ignoresSafeArea().overlay { Text("COMPASS").tracking(5) }
            }
        }
        .environmentObject(backend)
        .environmentObject(voice)
        .environmentObject(watch)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { RoutineRefresh.schedule(); lock() }
        }
    }

    private var unlockView: some View {
        VStack(spacing: 22) {
            Image(systemName: "location.north.circle")
                .font(.system(size: 58, weight: .ultraLight))
                .foregroundStyle(CompassStyle.gold)
            Text("COMPASS")
                .font(.system(size: 27, weight: .medium, design: .rounded))
                .tracking(6)
            Text(status).font(.callout).foregroundStyle(CompassStyle.muted)
            Button {
                Task { await authenticate() }
            } label: {
                Label(authenticating ? "Authenticating…" : "Unlock Compass", systemImage: "faceid")
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
            }
            .buttonStyle(.borderedProminent)
            .tint(CompassStyle.gold)
            .foregroundStyle(.black)
            .disabled(authenticating)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { GoldTerrain().ignoresSafeArea().opacity(0.6) }
        .background(Color.black)
    }

    @MainActor
    private func authenticate() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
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

    private func lock() {
        voice.stop()
        unlocked = false
        status = "Compass locked."
    }
}

private struct NativeCompassTabView: View {
    let onLock: () -> Void

    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var tab = 0
    @State private var routineError = ""
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("compass.shortcut") private var shortcut = -1

    var body: some View {
        TabView(selection:$tab) {
            HomeScreen(tab:$tab).tabItem { Label("Home", systemImage: "square.grid.2x2") }.tag(0)
            PlannerScreen().tabItem { Label("Planner", systemImage: "calendar") }.tag(1)
            AssistantScreen().tabItem { Label("Assistant", systemImage: "sparkles") }.tag(2)
            MoreScreen().tabItem { Label("More", systemImage: "square.grid.3x3") }.tag(3)
            SettingsScreen(onLock: onLock).tabItem { Label("Settings", systemImage: "gearshape") }.tag(4)
        }
        .tint(Atlas.gold)
        .animation(reduce || !motion ? nil : .easeOut(duration:0.22),value:tab)
        .onChange(of:shortcut,initial:true) { _, value in
            if (0...4).contains(value) { tab = value; shortcut = -1 }
        }
        .task(id:phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                do { try CompassRoutine.process(db.container); try ReviewJournal.prepare(db.container); try ScheduledMissions.process(db.container); routineError = "" }
                catch { routineError = "Routines will retry. " + error.localizedDescription }
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
            }
        }
        .safeAreaInset(edge:.top) { if !routineError.isEmpty { Text(routineError).font(.caption) } }
    }
}

private struct HomeScreen: View {
    @Binding var tab: Int
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("home.focus") private var focus = true
    @AppStorage("home.direction") private var direction = true
    @AppStorage("home.totals") private var totals = true
    @AppStorage("home.shortcuts") private var shortcuts = true
    private var today: [CompassTask] { tasks.filter { Calendar.current.isDateInToday($0.dueDate) } }
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var profile: [CompassMemory]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    private var openTasks: [CompassTask] { tasks.filter { !$0.isComplete } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                            .font(.caption.weight(.medium)).tracking(2).foregroundStyle(CompassStyle.gold)
                        Text(greeting).font(.largeTitle.weight(.semibold)).fontDesign(.rounded)
                        NavigationLink { ProfileInterview() } label: {
                            Text(profile.first(where: { $0.title == ProfileInterview.name })?.content ?? "Personalize your day")
                                .lineLimit(2)
                        }
                    }
                    Button { tab = 1 } label: {
                        DayCompass(done:today.filter(\.isComplete).count,total:today.count)
                    }.buttonStyle(.plain)
                    Button { tab = 2 } label: {
                        HStack {
                            Image(systemName:"waveform").font(.title2)
                            Text("Talk to Friday").font(.headline)
                            Spacer()
                            Image(systemName:"arrow.up.right")
                        }.padding(16).foregroundStyle(.black).background(Atlas.metal,in:Capsule())
                    }
                    if shortcuts {
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:16) {
                                NavigationLink("Tools") { ToolLibrary() }
                                NavigationLink("Memory") { NativeMemoryScreen() }
                                NavigationLink("Money") { NativeFinanceScreen() }
                                NavigationLink("Routines") { RoutineDesk() }
                                NavigationLink("Studio") { NativeStudio() }
                                NavigationLink("Insights") { WeeklyInsights() }
                            }.buttonStyle(.bordered)
                        }
                    }
                    if totals {
                        NavigationLink { TrendsDashboard() } label: {
                            Label("Explore daily trends", systemImage:"chart.xyaxis.line").font(.headline)
                                .frame(maxWidth:.infinity, alignment:.leading).padding(14)
                                .background(Atlas.gold.opacity(0.12), in:RoundedRectangle(cornerRadius:16))
                        }.tint(Atlas.gold)
                        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing:12)) : AnyLayout(HStackLayout(spacing:12))
                        layout {
                            NavigationLink { TasksScreen() } label: { MetricCard(title:"TO DO",value:String(openTasks.count),symbol:"checkmark.circle") }
                            NavigationLink { GoalsScreen() } label: { MetricCard(title:"GOALS",value:String(goals.filter { !$0.isComplete }.count),symbol:"scope") }
                        }.buttonStyle(.plain)
                    }
                    if focus {
                        DailySuggestion()
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeading(title: "Today's focus", subtitle: "Your next steps")
                        if openTasks.isEmpty {
                            EmptyPanel(symbol: "sun.max", title: "Clear runway", detail: "Add a task in Planner or Tasks to give today some direction.")
                        } else {
                            ForEach(Array(openTasks.prefix(4))) { task in
                                HStack(spacing: 12) {
                                    Image(systemName: "circle").foregroundStyle(CompassStyle.gold)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(task.title)
                                        Text(task.dueDate.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(CompassStyle.muted)
                                    }
                                    Spacer()
                                }
                                .padding(14).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }
                    }
                    if direction {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeading(title: "Your direction", subtitle: "Keep the bigger picture visible")
                        if let goal = goals.first(where: { !$0.isComplete }) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(goal.title).font(.headline)
                                if !goal.detail.isEmpty {
                                    Text(goal.detail).font(.subheadline).foregroundStyle(CompassStyle.muted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                        } else {
                            EmptyPanel(symbol: "scope", title: "Set a direction", detail: "Add a goal to keep your priorities visible.")
                        }
                    }
                    }
                    Menu {
                        Toggle("Quick links",isOn:$shortcuts)
                        Toggle("Totals",isOn:$totals)
                        Toggle("Focus",isOn:$focus)
                        Toggle("Goals",isOn:$direction)
                    } label: { Label("Customize Home",systemImage:"slider.horizontal.3") }
                }
                .padding(20)
            }
            .background(Color.black)
            .toolbar(.hidden, for: .navigationBar)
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

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 12 { return "Good morning." }
        if hour < 17 { return "Good afternoon." }
        return "Good evening."
    }
}

private struct PlannerScreen: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Environment(\.modelContext) private var modelContext
    @State private var showingAdd = false
    @State private var period = 0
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
            List {
                WeekRail(tasks:tasks, day:$chosenDay).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if let chosenDay {
                    Button(chosenDay.formatted(date:.long,time:.omitted) + " · Clear filter") { self.chosenDay = nil }
                } else {
                Picker("Show", selection: $period) {
                    Text("All").tag(0)
                    Text("Today").tag(1)
                    Text("Tomorrow").tag(2)
                    Text("Overdue").tag(3)
                }.pickerStyle(.segmented)
                }
                NavigationLink("Week and month planner") { MonthPlan() }
                NavigationLink("Plan around calendar events") { AdaptivePlanner() }
                NavigationLink("Apple Calendar") { NativeCalendarScreen() }
                NavigationLink("Reminders") { NativeReminderScreen() }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
                Section("Timeline") {
                    if visible.isEmpty {
                        ContentUnavailableView("Nothing scheduled", systemImage: "calendar", description: Text("Add a task to start planning."))
                    }
                    ForEach(visible) { TaskRow(task: $0) }
                        .onDelete { offsets in
                            let snapshot = visible
                            for index in offsets { modelContext.delete(snapshot[index]) }
                            do { try modelContext.save(); failure = "" }
                            catch { modelContext.rollback(); failure = error.localizedDescription }
                        }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Planner")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus") } } }
            .sheet(isPresented: $showingAdd) { AddTaskSheet(tomorrow: period == 2, selectedDate:chosenDay) }
        }
    }
}

struct TasksScreen: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                Section("Open") {
                    ForEach(tasks.filter { !$0.isComplete }) { TaskRow(task: $0) }
                }
                Section("Completed") {
                    ForEach(tasks.filter(\.isComplete)) { TaskRow(task: $0) }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Tasks")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus") } } }
            .sheet(isPresented: $showingAdd) { AddTaskSheet() }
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
                    .foregroundStyle(task.isComplete ? CompassStyle.gold : CompassStyle.muted)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).foregroundStyle(task.isComplete ? CompassStyle.muted : .white).strikethrough(task.isComplete)
                    Text(task.dueDate.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(CompassStyle.muted)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(task.isComplete ? "Completed" : "Open")
        .swipeActions(edge: .leading) {
            Button("Edit") { editing = true }.tint(.blue)
        }
        .sheet(isPresented: $editing) { AddTaskSheet(original: task) }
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

    var body: some View {
        NavigationStack {
            Form {
                TextField("What needs doing?", text: $title)
                DatePicker("Due date", selection: $dueDate)
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            }
             .onAppear {
                if let original { title = original.title; dueDate = original.dueDate }
                else if let selectedDate { dueDate = Calendar.current.date(bySettingHour:9,minute:0,second:0,of:selectedDate) ?? selectedDate }
                else if tomorrow { dueDate = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now }
            }
            .navigationTitle(original == nil ? "New task" : "Edit task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        if let original {
                            original.title = clean
                            original.dueDate = dueDate
                            original.updatedAt = .now
                        } else {
                            modelContext.insert(CompassTask(title: clean, dueDate: dueDate))
                        }
                        do { try modelContext.save(); dismiss() }
                        catch { modelContext.rollback(); failure = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct GoalsScreen: View {
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    @Environment(\.modelContext) private var modelContext
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                if goals.isEmpty {
                    ContentUnavailableView("No goals yet", systemImage: "scope", description: Text("Add one outcome you want to move toward."))
                }
                ForEach(goals) { goal in
                    Button { goal.isComplete.toggle(); goal.updatedAt = .now } label: {
                        HStack(spacing: 12) {
                            Image(systemName: goal.isComplete ? "checkmark.circle.fill" : "circle").foregroundStyle(CompassStyle.gold)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(goal.title).foregroundStyle(.primary)
                                if !goal.detail.isEmpty {
                                    Text(goal.detail).font(.caption).foregroundStyle(CompassStyle.muted)
                                }
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(goals[index]) }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Goals")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus") } } }
            .sheet(isPresented: $showingAdd) { AddGoalSheet() }
        }
    }
}

private struct AddGoalSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var detail = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Goal", text: $title)
                TextField("Why does this matter?", text: $detail, axis: .vertical).lineLimit(2...4)
            }
            .navigationTitle("New goal").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        modelContext.insert(CompassGoal(title: clean, detail: detail))
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct SettingsScreen: View {
    @AppStorage("compass.motion") private var motion = true
    let onLock: () -> Void
    var body: some View {
        NavigationStack {
            List {
                Section("Privacy") {
                    NavigationLink("Permissions and diagnostics") { PermissionDesk() }
                    Label("Protected by Face ID or device passcode", systemImage: "faceid")
                    Text("Tasks and goals are stored locally on this iPhone.")
                        .font(.footnote).foregroundStyle(CompassStyle.muted)
                }
                Section("Connections") {
                    NativeSettingsLinks()
                }
                Section("App") {
                    Toggle("Dashboard motion",isOn:$motion)
                    LabeledContent("Version", value: "1.2 • 3")
                    LabeledContent("Browser dependency", value: "None")
                    LabeledContent("Data", value: "On-device")
                }
                Section {
                    Button(role: .destructive, action: onLock) {
                        Label("Lock Compass", systemImage: "lock.fill")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Settings")
        }
    }
}

private struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(CompassStyle.gold)
            Text(value).font(.system(size: 30, weight: .semibold, design: .rounded))
            Text(title).font(.caption2.weight(.medium)).tracking(1.5).foregroundStyle(CompassStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SectionHeading: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.semibold))
            Text(subtitle).font(.caption).foregroundStyle(CompassStyle.muted)
        }
    }
}

private struct EmptyPanel: View {
    let symbol: String
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(CompassStyle.gold)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(CompassStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 16))
    }
}
