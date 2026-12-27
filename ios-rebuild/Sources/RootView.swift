import SwiftUI
import Combine
import UIKit

@MainActor
final class CompassPageHistory: ObservableObject {
    @Published private(set) var current = "home"
    @Published private(set) var previous: [String] = []
    @Published private(set) var upcoming: [String] = []

    func open(_ page: String) {
        guard page != current else { return }
        previous = Array((previous + [current]).suffix(50))
        upcoming.removeAll()
        switchPage(page)
    }
    func back() {
        guard let page = previous.popLast() else { return }
        upcoming.append(current)
        switchPage(page)
    }
    func forward() {
        guard let page = upcoming.popLast() else { return }
        previous.append(current)
        switchPage(page)
    }
    private func switchPage(_ page: String) {
        dismissCompassKeyboard()
        current = page
    }
}

@MainActor
func dismissCompassKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct CompassPageButtons: View {
    @EnvironmentObject private var pages: CompassPageHistory
    var body: some View {
        HStack(spacing: 0) {
            Button(action: pages.back) {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.disabled(pages.previous.isEmpty).accessibilityLabel("Previous tab")
            Button(action: pages.forward) {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }.disabled(pages.upcoming.isEmpty).accessibilityLabel("Next tab")
        }
    }
}

extension View {
    func compassKeyboardControls() -> some View {
        self.scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { dismissCompassKeyboard() }
                }
            }
    }
    func compassPageControls() -> some View {
        self.navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { CompassPageButtons() } }
    }
}
import LocalAuthentication
import SwiftData

enum CompassStyle {
    static let gold = Color(red: 0.82, green: 0.68, blue: 0.39)
    static let panel = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let muted = Color.white.opacity(0.72)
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
                NativeCompassTabView(onLock: lock)
            } else {
                unlockView
            }
        }
        .preferredColorScheme(.dark)
        .tint(CompassStyle.gold)
        .toolbarBackground(Color.black, for: .tabBar, .navigationBar)
        .toolbarBackground(.visible, for: .tabBar, .navigationBar)
        .environment(\.defaultMinListRowHeight, 50)
        .fontDesign(.rounded)
        .safeAreaInset(edge: .top, spacing: 0) {
            if unlocked && voice.privateActive {
                HStack {
                    Image(systemName: "mic.fill")
                    Text("Private voice").font(.subheadline.bold())
                    if let end = voice.sessionUntil { Text(end, style: .timer).monospacedDigit() }
                    Spacer()
                    Button("Stop") { voice.stopPrivate() }.buttonStyle(.bordered)
                }.padding(.horizontal).padding(.vertical, 5).background(CompassStyle.panel)
            }
        }
        .environmentObject(backend)
        .environmentObject(voice)
        .environmentObject(watch)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if !voice.privateActive { voice.stopListening(); voice.stopSpeaking(); voice.releaseIfIdle() }
                lock()
            }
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
            if voice.privateActive {
                Button("Stop private voice") { voice.stopPrivate() }.buttonStyle(.bordered)
            }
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
        unlocked = false
        status = "Compass locked."
    }
}

private struct NativeCompassTabView: View {
    let onLock: () -> Void

    @StateObject private var pages = CompassPageHistory()
    @State private var keyboardVisible = false
    private var selection: String { pages.current }
    @AppStorage("compass.preview.enabled") private var previewEnabled = false
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var voice: CompassVoice
    @State private var lastInteraction = Date.now
    @State private var preview = false
    private let previewPages = ["Home", "Assistant", "Planner", "Memory", "Agents", "Finances", "Health", "Goals", "Studio", "Tools", "Profile", "Settings"]


    var body: some View {
        TabView(selection: Binding(get: { pages.current }, set: { pages.open($0) })) {
            HomeScreen().tabItem { Label("Home", systemImage: "square.grid.2x2") }.tag("home")
            PlannerScreen().tabItem { Label("Planner", systemImage: "calendar") }.tag("planner")
            AssistantScreen(navigate: { pages.open($0) }).tabItem { Label("Assistant", systemImage: "sparkles") }.tag("assistant")
            MoreScreen().tabItem { Label("More", systemImage: "square.grid.3x3") }.tag("more")
            SettingsScreen(onLock: onLock).tabItem { Label("Settings", systemImage: "gearshape") }.tag("settings")
        }
        .tint(CompassStyle.gold)
        .environmentObject(pages)
        .compassKeyboardControls()
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
            lastInteraction = .now
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
            lastInteraction = .now
        }
        .simultaneousGesture(TapGesture().onEnded { lastInteraction = .now })
        .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { _ in lastInteraction = .now })
        .onChange(of: selection) { _, _ in lastInteraction = .now }
        .onChange(of: phase) { _, _ in lastInteraction = .now; preview = false }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { return }
                if previewEnabled && !keyboardVisible && phase == .active && !voice.listening && !voice.isSpeaking && Date.now.timeIntervalSince(lastInteraction) >= 180 {
                    preview = true
                }
            }
        }
        .fullScreenCover(isPresented: $preview, onDismiss: { lastInteraction = .now }) {
            CompassIdleShowcase(pages: previewPages)
        }
        .safeAreaInset(edge: .bottom) {
            if selection == "settings" && !keyboardVisible {
                HStack {
                    Toggle("Idle preview", isOn: $previewEnabled).font(.caption)
                    Button("Preview") { preview = true }.font(.caption)
                }.padding(12).background(Color.black)
            }
        }
    }
}

private struct CompassIdleShowcase: View {
    let pages: [String]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    private let symbols = ["house","sparkles","calendar","circle.hexagongrid","brain","chart.bar","heart.text.square","scope","doc.text","square.grid.3x3","person.crop.circle","gearshape"]
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("COMPASS").tracking(5).foregroundStyle(CompassStyle.gold)
                Spacer()
                Button("Exit") { dismiss() }
            }.padding()
            Text(pages[index]).font(.title.weight(.light))
            CompassSafePreview(page: pages[index], symbol: symbols[index % symbols.count])
                .allowsHitTesting(false).accessibilityHidden(true)
            HStack {
                Button { index = (index + pages.count - 1) % pages.count } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous interface")
                Spacer()
                Text("\(index + 1) / \(pages.count)").font(.caption.monospacedDigit())
                Spacer()
                Button { index = (index + 1) % pages.count } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next interface")
            }.padding()
        }
        .background(Color.black)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if Task.isCancelled { return }
                if !reduced { index = (index + 1) % pages.count }
            }
        }
    }
}

private struct HomeScreen: View {
    @AppStorage("compass.home.order") private var order = ""
    @AppStorage("compass.home.hidden") private var hidden = ""
    @State private var editing = false
    @State private var clock = Date.now
    private var visibleModules: [HomeModule] {
        let saved = HomeModule.decode(order)
        let off = HomeModule.decode(hidden)
        return (saved + HomeModule.allCases.filter { !saved.contains($0) }).filter { !off.contains($0) }
    }

    @ViewBuilder private func module(_ item: HomeModule) -> some View {
        switch item {
        case .today: dashboard
        case .shortcuts: shortcuts
        case .money: HomeFinance()
        case .motion: HomeActivity()
        case .agenda: HomeAgenda()
        case .advice:
            HomeAdvice(overdue: openTasks.filter { $0.dueDate < clock }.count,
                       dueToday: today.filter { !$0.isComplete }.count,
                       goalCount: goals.filter { !$0.isComplete }.count,
                       nextTitle: openTasks.first?.title, goal: goals.first { !$0.isComplete }?.title, focus: focus)
        case .progress:
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Life progression", subtitle: "Your recorded completion rates")
            ProgressView(value: Double(tasks.filter(\.isComplete).count), total: Double(max(1, tasks.count))) {
                Text("Tasks completed: \(tasks.filter(\.isComplete).count) / \(tasks.count)")
            }.tint(CompassStyle.gold)
            ProgressView(value: Double(goals.filter(\.isComplete).count), total: Double(max(1, goals.count))) {
                Text("Goals completed: \(goals.filter(\.isComplete).count) / \(goals.count)")
            }.tint(CompassStyle.gold)
        }.padding(16).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 16))
        case .tasks:
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Up next", subtitle: "Open tasks in due date order")
            if openTasks.isEmpty {
                EmptyPanel(symbol: "sun.max", title: "Clear runway", detail: "Add a task in Planner or Tasks to give today some direction.")
            } else {
                ForEach(Array(openTasks.prefix(4))) { task in
                    TaskRow(task: task).buttonStyle(.plain)
                        .padding(14).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        case .goals:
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
    }

    @EnvironmentObject private var pages: CompassPageHistory
    @AppStorage("compass.profile.displayName") private var displayName = ""
    @AppStorage("compass.profile.focus") private var focus = ""
    @State private var addingTask = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var today: [CompassTask] { tasks.filter { Calendar.current.isDateInToday($0.dueDate) } }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("TODAY").font(.caption.bold()).tracking(2).foregroundStyle(CompassStyle.gold)
                    Text(today.isEmpty ? "No tasks scheduled" : "\(today.filter(\.isComplete).count) of \(today.count) done")
                        .font(.title3.bold())
                    if let next = openTasks.first {
                        Text(next.title).lineLimit(2)
                        Text((next.dueDate < clock ? "Overdue · " : "Due · ") + next.dueDate.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(next.dueDate < clock ? Color.orange : CompassStyle.muted)
                    }
                }
                Spacer()
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 7)
                    Circle().trim(from: 0, to: CGFloat(today.filter(\.isComplete).count) / CGFloat(max(1, today.count)))
                        .stroke(CompassStyle.gold, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(today.isEmpty ? "–" : "\(Int(100 * today.filter(\.isComplete).count / max(1, today.count)))%").font(.subheadline.bold()).minimumScaleFactor(0.6).foregroundStyle(CompassStyle.gold)
                }.frame(width: 68, height: 68).accessibilityHidden(true)
            }
            HStack {
                Button { pages.open("planner") } label: { Label("Planner", systemImage: "calendar") }
                Spacer()
                Button { addingTask = true } label: { Label("Add task", systemImage: "plus") }
            }.buttonStyle(.bordered)
        }
        .padding(18).background(LinearGradient(colors: [CompassStyle.gold.opacity(0.15), CompassStyle.panel], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(CompassStyle.gold.opacity(0.24), lineWidth: 1).allowsHitTesting(false))
    }

    private var shortcuts: some View {
        VStack(spacing: 12) {
            Button { pages.open("assistant") } label: {
                HStack {
                    Image(systemName: "sparkles")
                    Text("Ask Compass").font(.headline)
                    Spacer()
                    CompassGoldField(active: false, reduced: reduceMotion, amplitude: 0)
                        .frame(width: 92, height: 46).clipped().allowsHitTesting(false).accessibilityHidden(true)
                    Image(systemName: "chevron.right")
                }.padding(.horizontal, 16).padding(.vertical, 6)
                    .background(CompassStyle.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
            }
            HStack(spacing: 12) {
                NavigationLink { TasksScreen() } label: {
                    MetricCard(title: "TO DO", value: "\(openTasks.count)", symbol: "checkmark.circle")
                }
                NavigationLink { GoalsScreen() } label: {
                    MetricCard(title: "GOALS", value: "\(goals.filter { !$0.isComplete }.count)", symbol: "scope")
                }
            }.buttonStyle(.plain)
            NavigationLink { NativeDailyBriefingScreen() } label: {
                Label("Daily briefing", systemImage: "sun.max").frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.bordered)
        }
    }
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    private var openTasks: [CompassTask] { tasks.filter { !$0.isComplete } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(clock.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                            .font(.caption.weight(.medium)).tracking(2).foregroundStyle(CompassStyle.gold)
                        Text(displayName.isEmpty ? greeting : String(greeting.dropLast()) + ", " + displayName).font(.largeTitle.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        if !focus.isEmpty { Text(focus).foregroundStyle(CompassStyle.muted) }
                    }
                    ForEach(visibleModules) { item in
                        module(item)
                    }
                    if visibleModules.isEmpty {
                        Button("Choose dashboard cards") { editing = true }.buttonStyle(.bordered)
                    }
                }
                .padding(20)
            }
            .background(Color.black)
            .navigationTitle("Compass")
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { clock = $0 }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Customize Home")
                }
            }
            .sheet(isPresented: $editing) { HomeLayoutEditor(order: $order, hidden: $hidden) }
            .compassPageControls()
            .sheet(isPresented: $addingTask) { AddTaskSheet() }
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

    var body: some View {
        NavigationStack {
            List {
                Section("Daily timeline") {
                    ForEach(tasks.filter { Calendar.current.isDateInToday($0.dueDate) }) { task in
                        HStack(alignment: .top, spacing: 12) {
                            Text(task.dueDate, style: .time).font(.caption.monospacedDigit()).foregroundStyle(CompassStyle.gold)
                            Rectangle().fill(CompassStyle.gold.opacity(0.5)).frame(width: 2)
                            TaskRow(task: task)
                        }
                    }
                    if !tasks.contains(where: { Calendar.current.isDateInToday($0.dueDate) }) {
                        Text("No tasks scheduled today.").foregroundStyle(CompassStyle.muted)
                    }
                }
                Section("All tasks") {
                    if tasks.isEmpty {
                        ContentUnavailableView("Nothing scheduled", systemImage: "calendar", description: Text("Add a task to start planning."))
                    }
                    ForEach(tasks) { TaskRow(task: $0) }
                        .onDelete { offsets in
                            for index in offsets { modelContext.delete(tasks[index]) }
                        }
                }
            }
            .scrollContentBackground(.hidden).background(Color.black)
            .navigationTitle("Planner").compassPageControls()
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingAdd = true } label: { Image(systemName: "plus") } } }
            .sheet(isPresented: $showingAdd) { AddTaskSheet() }
        }
    }
}

struct TasksScreen: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @State private var showingAdd = false

    var body: some View {
        Group {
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
    var body: some View {
        Button { task.isComplete.toggle(); task.updatedAt = .now } label: {
            HStack(spacing: 12) {
                Image(systemName: task.isComplete ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isComplete ? CompassStyle.gold : CompassStyle.muted)
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).foregroundStyle(task.isComplete ? CompassStyle.muted : .white).strikethrough(task.isComplete)
                    Text(task.dueDate.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption).foregroundStyle(CompassStyle.muted)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}

private struct AddTaskSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var dueDate = Date.now

    var body: some View {
        NavigationStack {
            Form {
                TextField("What needs doing?", text: $title)
                DatePicker("Due date", selection: $dueDate, displayedComponents: .date)
            }
            .compassKeyboardControls()
            .navigationTitle("New task").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        modelContext.insert(CompassTask(title: clean, dueDate: dueDate))
                        dismiss()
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
        Group {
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
            .compassKeyboardControls()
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
    let onLock: () -> Void
    var body: some View {
        NavigationStack {
            List {
                Section("Personal workspace") {
                    NavigationLink { CompassProfilePanel() } label: {
                        Label("Profile and preferences", systemImage: "person.crop.circle")
                    }
                    Label("Black and gold appearance", systemImage: "paintpalette")
                }
                Section("Privacy") {
                    Label("Protected by Face ID or device passcode", systemImage: "faceid")
                    Text("Tasks and goals are stored locally on this iPhone.")
                        .font(.footnote).foregroundStyle(CompassStyle.muted)
                }
                Section("Connections") {
                    NativeSettingsLinks()
                }
                Section("App") {
                    LabeledContent("Interface", value: "Native SwiftUI")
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
            .navigationTitle("Settings").compassPageControls()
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

struct CompassProfilePanel: View {
    @AppStorage("compass.profile.displayName") private var name = ""
    @AppStorage("compass.profile.focus") private var focus = ""
    @Query private var tasks: [CompassTask]
    @Query private var goals: [CompassGoal]
    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Image(systemName: "person.crop.circle").font(.system(size: 64, weight: .ultraLight)).foregroundStyle(CompassStyle.gold)
                    Text(name.isEmpty ? "Your Compass" : name).font(.title2)
                }.frame(maxWidth: .infinity)
                TextField("Display name", text: $name)
                TextField("Current focus", text: $focus)
            }
            Section("Life progression") {
                LabeledContent("Tasks completed", value: "\(tasks.filter(\.isComplete).count)")
                LabeledContent("Goals completed", value: "\(goals.filter(\.isComplete).count)")
            }
            Section("Privacy") { Text("Profile preferences are stored on this device.") }
        }.scrollContentBackground(.hidden).background(Color.black).navigationTitle("Profile")
    }
}

private struct CompassSafePreview: View {
    let page: String
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var rows: [String] {
        switch page {
        case "Home": return ["Daily overview", "Task progression", "Upcoming priorities"]
        case "Assistant": return ["Voice conversation", "Local commands", "AI conversation"]
        case "Planner": return ["Morning", "Afternoon", "Evening"]
        case "Memory": return ["Saved memories", "Preferences", "Recent updates"]
        case "Agents": return ["Research", "Analysis", "Review"]
        case "Finances": return ["Accounts", "Spending", "Savings"]
        case "Health": return ["Activity", "Exercise", "Recovery"]
        case "Goals": return ["Milestones", "Progress", "Completed goals"]
        case "Studio": return ["Documents", "Drafts", "Daily notes"]
        case "Tools": return ["Agents", "Studio", "Memory"]
        case "Profile": return ["Personal workspace", "Focus", "Preferences"]
        default: return ["Appearance", "Privacy", "Connections"]
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("DEMO PREVIEW").font(.caption.weight(.medium)).tracking(3).foregroundStyle(CompassStyle.gold)
                if page == "Assistant" || page == "Memory" {
                    CompassGoldField(active: page == "Assistant", reduced: reduced).frame(height: 140)
                } else {
                    Image(systemName: symbol).font(.system(size: 52, weight: .ultraLight))
                        .foregroundStyle(CompassStyle.gold).frame(maxWidth: .infinity).padding(24)
                }
                if ["Home", "Goals", "Agents", "Health", "Finances"].contains(page) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(0..<7) { index in
                            RoundedRectangle(cornerRadius: 5)
                                .fill(CompassStyle.gold.opacity(0.35 + Double(index) * 0.09))
                                .frame(height: CGFloat([24, 40, 32, 58, 46, 68, 80][index]))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityLabel("Illustrative chart, sample data")
                }
                ForEach(rows, id: \.self) { row in
                    HStack {
                        Text(row).font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(CompassStyle.muted)
                    }.padding(18).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(CompassStyle.gold.opacity(0.16), lineWidth: 1))
                }
                Text("Sample interface. No personal data or actions.").font(.caption).foregroundStyle(CompassStyle.muted)
            }.padding(20)
        }
    }
}
