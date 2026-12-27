import SwiftUI
import Charts
import EventKit
import CoreMotion

enum HomeModule: String, CaseIterable, Identifiable {
    case today = "Today", shortcuts = "Quick actions", agenda = "Upcoming events"
    case advice = "Suggested next step", motion = "Activity", money = "Finances"
    case tasks = "Tasks", goals = "Goals", progress = "Progress"
    var id: String { rawValue }
    static func decode(_ value: String) -> [HomeModule] {
        var result: [HomeModule] = []
        for name in value.components(separatedBy: "|") {
            if let module = HomeModule(rawValue: name), !result.contains(module) { result.append(module) }
        }
        return result
    }
}

struct HomeLayoutEditor: View {
    @Binding var order: String
    @Binding var hidden: String
    @Environment(\.dismiss) private var dismiss
    private var modules: [HomeModule] {
        let saved = HomeModule.decode(order)
        return saved + HomeModule.allCases.filter { !saved.contains($0) }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(modules) { module in
                        Toggle(module.rawValue, isOn: Binding(get: {
                            !HomeModule.decode(hidden).contains(module)
                        }, set: { visible in
                            var off = HomeModule.decode(hidden).filter { $0 != module }
                            if !visible { off.append(module) }
                            hidden = off.map(\.rawValue).joined(separator: "|")
                        }))
                    }.onMove { source, destination in
                        var items = modules
                        items.move(fromOffsets: source, toOffset: destination)
                        order = items.map(\.rawValue).joined(separator: "|")
                    }
                } footer: { Text("Drag to reorder. Turn off a card to hide it from Home.") }
                Button("Restore default layout") { order = ""; hidden = "" }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Home").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }.preferredColorScheme(.dark).tint(CompassStyle.gold)
    }
}

private struct HomePanel<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(CompassStyle.gold)
            content()
        }.frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).background(CompassStyle.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08), lineWidth: 1).allowsHitTesting(false))
    }
}

struct HomeAgenda: View {
    @StateObject private var calendar = CompassCalendar()
    @Environment(\.scenePhase) private var phase
    @State private var loading = false
    @State private var checked = false
    @State private var expanded = false
    private var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    private func reload(_ request: Bool = false) async {
        guard !loading, allowed || request else { return }
        loading = true
        await calendar.requestAndLoad()
        checked = true
        loading = false
    }
    var body: some View {
        HomePanel(title: "Upcoming events", icon: "calendar") {
            if allowed {
                TimelineView(.everyMinute) { tick in
                    let events = Array(calendar.events.filter { $0.endDate > tick.date }.prefix(expanded ? 10 : 3))
                    if events.isEmpty && checked { Text("No upcoming events in the next 30 days.").font(.subheadline) }
                    ForEach(events.indices, id: \.self) { index in
                        let event = events[index]
                        VStack(alignment: .leading, spacing: 3) {
                            Text((event.startDate <= tick.date && !event.isAllDay ? "Now · " : "") + (event.title ?? "Untitled event")).font(.subheadline.bold()).lineLimit(2)
                            Text(event.startDate.formatted(date: .abbreviated, time: event.isAllDay ? .omitted : .shortened) + (event.isAllDay ? " · All day" : ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if calendar.events.filter({ $0.endDate > Date.now }).count > 3 {
                    Button(expanded ? "Show fewer" : "Show up to 10") { expanded.toggle() }
                }
                NavigationLink("Open calendar", value: "calendar")
            } else {
                Text(checked || EKEventStore.authorizationStatus(for: .event) == .denied ? "Allow full calendar access in iPhone Settings to show events." : "Show your next three calendar events here.").font(.subheadline)
            }
            if loading { ProgressView() }
            else { Button(allowed ? "Refresh events" : "Connect calendar") { Task { await reload(true) } } }
        }
        .task { await reload() }
        .onChange(of: phase) { _, value in if value == .active { Task { await reload() } } }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            Task { await reload() }
        }
    }
}

@MainActor
private final class HomeMotionFeed: ObservableObject {
    private let meter = CMPedometer()
    @Published var steps: Int?
    @Published var meters: Double?
    @Published var flights: Int?
    @Published var status = "Use Motion & Fitness to count activity recorded by this iPhone."
    private var session = UUID()
    func stop() { session = UUID(); meter.stopUpdates() }
    func start() {
        stop()
        steps = nil; meters = nil; flights = nil
        guard CMPedometer.isStepCountingAvailable() else { status = "Step counting unavailable on this device."; return }
        let token = session
        status = "Reading activity…"
        let midnight = Calendar.current.startOfDay(for: .now)
        meter.startUpdates(from: midnight) { [weak self] data, error in
            let count = data?.numberOfSteps.intValue
            let distance = data?.distance?.doubleValue
            let floors = data?.floorsAscended?.intValue
            let failed = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.session == token else { return }
                self.steps = count
                self.meters = distance
                self.flights = floors
                self.status = failed ? "Check Motion & Fitness access in Settings." : "iPhone only · Updated " + Date.now.formatted(date: .omitted, time: .shortened)
            }
        }
    }
}

struct HomeActivity: View {
    @AppStorage("compass.home.stepGoal") private var goal = 8000
    @StateObject private var feed = HomeMotionFeed()
    @AppStorage("compass.home.motion") private var enabled = false
    @Environment(\.scenePhase) private var phase
    @State private var visible = false
    private func update() {
        if enabled && visible && phase == .active { feed.start() } else { feed.stop() }
    }
    var body: some View {
        HomePanel(title: "Activity today", icon: "figure.walk") {
            if enabled {
                if let steps = feed.steps {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle().stroke(Color.gray.opacity(0.3), lineWidth: 6)
                            Circle().trim(from: 0, to: min(1, CGFloat(steps) / CGFloat(max(1, goal))))
                                .stroke(CompassStyle.gold, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: "figure.walk").foregroundStyle(CompassStyle.gold)
                        }.frame(width: 54, height: 54).accessibilityHidden(true)
                        Text(steps.formatted() + " steps").font(.title2.bold()).monospacedDigit()
                    }
                    Stepper("Goal · " + goal.formatted(), value: $goal, in: 500...50000, step: 500)
                    if let meters = feed.meters { LabeledContent("Miles", value: (meters / 1609.344).formatted(.number.precision(.fractionLength(2)))) }
                    if let floors = feed.flights { LabeledContent("Flights climbed", value: floors.formatted()) }
                }
                Text(feed.status).font(.caption).foregroundStyle(.secondary)
            } else { Text("Track steps, distance and flights climbed with this iPhone.").font(.subheadline) }
            Toggle("Live activity", isOn: $enabled).tint(CompassStyle.gold)
            #if !PERSONAL_BUILD
            NavigationLink("Apple Health") { NativeHealthScreen() }
            #endif
        }.onAppear { visible = true; update() }.onDisappear { visible = false; feed.stop() }
        .onChange(of: enabled) { _, _ in update() }
        .onChange(of: phase) { _, _ in update() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in update() }
    }
}

struct HomeFinance: View {
    @EnvironmentObject private var backend: CompassBackend
    @State private var revealed = false
    @State private var currency = ""
    @State private var available = false
    @State private var selected: Int?
    private var currencies: [String] {
        Set(backend.accounts.map { $0.currency ?? "USD" }).sorted()
    }
    private var code: String { currencies.contains(currency) ? currency : currencies.first ?? "USD" }
    private struct Balance: Identifiable {
        let id: Int
        let name: String
        let value: Double
    }
    private var balances: [Balance] {
        backend.accounts.enumerated().compactMap { index, account in
            guard (account.currency ?? "USD") == code,
                  let value = available ? account.available : account.current else { return nil }
            return Balance(id: index, name: account.name + (account.mask.map { " · " + $0 } ?? ""), value: value)
        }
    }
    private var plot: some View {
        let rows = balances
        return VStack(alignment: .leading, spacing: 12) {
            if currencies.count > 1 {
                Picker("Currency", selection: Binding(get: { code }, set: { currency = $0; selected = nil })) {
                    ForEach(currencies, id: \.self) { Text($0).tag($0) }
                }
            }
            Picker("Balance", selection: $available) {
                Text("Current").tag(false)
                Text("Available").tag(true)
            }.pickerStyle(.segmented).onChange(of: available) { _, _ in selected = nil }
            if rows.isEmpty {
                Text("No balances reported for this selection.").font(.caption)
            } else {
                Chart(rows) { row in
                    BarMark(x: .value("Account", String(row.id + 1)), y: .value("Balance", row.value))
                        .foregroundStyle(CompassStyle.gold.opacity(selected == nil || selected == row.id ? 1 : 0.35))
                        .cornerRadius(4)
                        .accessibilityLabel(row.name)
                        .accessibilityValue(row.value.formatted(.currency(code: code)))
                }.frame(height: 126)
                .chartXSelection(value: Binding<String?>(get: { selected.map { String($0 + 1) } }, set: { label in
                    if let label, let n = Int(label) { selected = n - 1 }
                }))
                ForEach(rows) { row in
                    Button { selected = selected == row.id ? nil : row.id } label: {
                        HStack {
                            Text("\(row.id + 1) · \(row.name)").multilineTextAlignment(.leading)
                            Spacer()
                            Text(row.value, format: .currency(code: code)).monospacedDigit()
                        }.font(.subheadline).padding(.vertical, 6)
                        .foregroundStyle(selected == row.id ? CompassStyle.gold : Color.primary)
                    }
                }
            }
        }
    }
    var body: some View {
        HomePanel(title: "Account balances", icon: "chart.bar.fill") {
            if backend.isConfigured {
                if !backend.accounts.isEmpty {
                    Button(revealed ? "Hide balances" : "Show balances") { revealed.toggle() }
                    if revealed { plot.privacySensitive() }
                } else { Text("Refresh to load linked accounts.").font(.subheadline) }
                if backend.busy { ProgressView() }
                else { Button("Refresh balances") { Task { await backend.refreshFinance() } } }
                if !backend.homeFinanceStatus.isEmpty { Text(backend.homeFinanceStatus).font(.caption).foregroundStyle(.secondary) }
                NavigationLink("Transactions and credit", value: "finances")
            } else {
                Text("Connect your Compass backend to view linked accounts.").font(.subheadline)
                NavigationLink("Connection settings", value: "backend")
            }
        }.onDisappear { revealed = false }
    }
}

struct HomeAdvice: View {
    let overdue: Int
    let dueToday: Int
    let goalCount: Int
    let nextTitle: String?
    let goal: String?
    let focus: String
    @EnvironmentObject private var backend: CompassBackend
    @State private var answer = ""
    @State private var working = false
    @State private var failed = false
    @State private var confirm = false
    private var local: String {
        if let nextTitle {
            return (overdue > 0 ? "Finish or reschedule the oldest overdue task" : "Start with your next task") + " · " + nextTitle
        }
        if let goal { return "Schedule one step toward " + goal }
        return focus.isEmpty ? "Choose one outcome for today and add a task." : "Add one task for your focus · " + focus
    }
    private var summary: String {
        "Overdue tasks \(overdue), open tasks due today \(dueToday), active goals \(goalCount)."
    }
    private func suggest() async {
        let snapshot = summary
        working = true; failed = false; answer = ""
        defer { working = false }
        do {
            let result = try await backend.ask("Recommend one concrete next action in under 35 words based on these counts. Do not invent personal details. " + snapshot, history: [])
            if snapshot == summary { answer = result.trimmingCharacters(in: .whitespacesAndNewlines); failed = answer.isEmpty }
        } catch { failed = true }
    }
    var body: some View {
        HomePanel(title: "Suggested next step", icon: "sparkles") {
            Text(local).font(.subheadline)
            if !answer.isEmpty { Text("Compass AI").font(.caption.bold()).foregroundStyle(CompassStyle.gold); Text(answer) }
            if failed { Text("AI unavailable. Your local suggestion is still shown.").font(.caption) }
            if working { ProgressView() }
            else if backend.isConfigured {
                Button("Ask AI for a suggestion") { confirm = true }
                    .confirmationDialog("Share only these counts with your AI backend?", isPresented: $confirm, titleVisibility: .visible) {
                        Button("Send counts") { Task { await suggest() } }
                        Button("Cancel", role: .cancel) {}
                    } message: { Text(summary) }
            } else { NavigationLink("Connect AI", value: "backend") }
        }.onChange(of: summary) { _, _ in answer = ""; failed = false }
    }
}
