import SwiftUI
import SwiftData

/// Group existing destinations without duplicating their implementations or
/// changing the IDs used by Friday, shortcuts, and saved workspace preferences.
private enum LifeDirectoryCategory: String, CaseIterable {
    case personal = "Personal"
    case financial = "Finance"
    case physical = "Physical health"
    case career = "Career and learning"
    case lifestyle = "Lifestyle"
    case production = "Production"
    case administration = "Tools and administration"

    static func area(for id: Int) -> Self {
        switch id {
        case 5, 16, 19, 26, 30, 39, 44, 48, 59: return .personal
        case 21, 37, 40, 43, 63: return .financial
        case 8, 22, 23, 27, 49, 52: return .physical
        case 3, 11, 28, 29, 31, 33, 36, 41, 56: return .career
        case 1, 2, 15, 17, 18, 25, 35, 42, 51, 53, 54, 65, 67: return .lifestyle
        case 6, 7, 9, 10, 12, 13, 32, 45, 46, 50, 55, 58: return .production
        default: return .administration
        }
    }

    var symbol: String {
        switch self {
        case .personal: return "person.crop.circle"
        case .financial: return "wallet.pass"
        case .physical: return "heart"
        case .career: return "briefcase"
        case .lifestyle: return "sun.max"
        case .production: return "pencil.and.ruler"
        case .administration: return "gearshape"
        }
    }

    var summary: String {
        switch self {
        case .personal: return "Profile, goals, habits and memory"
        case .financial: return "Spending, budgets, bills and forecasts"
        case .physical: return "Fitness, nutrition, sleep and daily logs"
        case .career: return "Projects, workload, research and skills"
        case .lifestyle: return "Calendar, routines, travel and focus"
        case .production: return "Studio, files, agents and communication"
        case .administration: return "Connections, security and recovery"
        }
    }
}

private struct LifeLaunchRow: View {
    let entry: WorkspaceEntry
    @AppStorage("workspace.pins") private var saved = ""
    private var pins: [Int] { FridayNavigation.uniquePins(saved, allowed: WorkspaceEntry.availableIDs) }
    private var pinned: Bool { pins.contains(entry.id) }
    private var action: String { pinned ? "Unpin" : "Pin to favorites" }

    private func toggle() {
        var updated = pins
        if pinned { updated.removeAll { $0 == entry.id } }
        else { updated.append(entry.id) }
        saved = FridayNavigation.mergingPins(updated, into: saved, allowed: WorkspaceEntry.availableIDs)
    }

    private var pinButton: some View {
        Button(action, systemImage: pinned ? "pin.slash" : "pin", action: toggle)
    }

    var body: some View {
        NavigationLink {
            entry.screen
        } label: {
            HStack {
                Label(entry.title, systemImage: entry.symbol)
                Spacer()
                if pinned { Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityHidden(true) }
            }
            .frame(minHeight: 44)
        }
        .accessibilityIdentifier("life.workspace.\(entry.id)")
        .accessibilityValue(pinned ? "Pinned" : "")
        .accessibilityAction(named: Text(action)) { toggle() }
        .contextMenu { pinButton }
        .swipeActions(edge: .leading) { pinButton.tint(.orange) }
    }
}

struct LifeDirectory: View {
    @AppStorage("workspace.pins") private var saved = ""
    @AppStorage("workspace.track") private var tracking = false
    @AppStorage("workspace.recent") private var recent = ""
    @State private var search = ""
    @State private var planner = false

    // Scope this immutable index to the current Personal or full binary.
    // Saved pins, visited IDs and permission decisions remain live.
    private static let entriesByID = Dictionary(grouping: WorkspaceEntry.all, by: \.id)
    private static let categories = Dictionary(grouping: WorkspaceEntry.all) {
        LifeDirectoryCategory.area(for: $0.id)
    }
    private static let searchEntries = WorkspaceEntry.all.map { item in
        (item, [item.title, item.group, item.terms, LifeDirectoryCategory.area(for: item.id).rawValue].joined(separator: " "))
    }

    private var words: [String] { search.split(whereSeparator: { $0.isWhitespace }).map(String.init) }
    private func ordered(_ raw: String) -> [WorkspaceEntry] {
        FridayNavigation.uniquePins(raw, allowed: WorkspaceEntry.availableIDs).compactMap { id in
            Self.entriesByID[id]?.first
        }
    }

    private var plannerButton: some View {
        Button {
            planner = true
        } label: {
            Label("Planner", systemImage: "calendar.day.timeline.left").frame(minHeight: 44)
        }
        .accessibilityIdentifier("life.planner")
    }

    @ViewBuilder private var browse: some View {
        let favorites = ordered(saved)
        let visited = tracking ? ordered(recent) : []
        Section {
            plannerButton
            NavigationLink {
                WorkspaceGrid().pageIdentity("MoreScreen").navigationTitle("All workspaces")
            } label: {
                Label("All workspaces", systemImage: "square.grid.2x2")
            }
            .accessibilityIdentifier("life.library")
        }
        if !favorites.isEmpty {
            Section("Favorites") { ForEach(favorites) { LifeLaunchRow(entry: $0) } }
        }
        Section {
            ForEach(LifeDirectoryCategory.allCases, id: \.self) { area in
                let entries = Self.categories[area] ?? []
                if !entries.isEmpty {
                    NavigationLink {
                        List(entries) { LifeLaunchRow(entry: $0) }
                            .navigationTitle(area.rawValue)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(area.rawValue).font(.headline)
                                Text(area.summary).font(.subheadline).foregroundStyle(.secondary)
                            }.padding(.vertical, 4)
                        } icon: { Image(systemName: area.symbol) }
                    }
                }
            }
        } header: { Text("Browse") }
          footer: { Text("Swipe right or touch and hold a workspace to pin it to Favorites.") }
        if !visited.isEmpty {
            Section("Recent") { ForEach(visited) { LifeLaunchRow(entry: $0) } }
        }
    }

    @ViewBuilder private var results: some View {
        let terms = words
        let found = Self.searchEntries.compactMap { pair -> WorkspaceEntry? in
            terms.allSatisfy { pair.1.localizedCaseInsensitiveContains($0) } ? pair.0 : nil
        }
        let plannerMatches = terms.allSatisfy { "Planner day week schedule deadlines tasks".localizedCaseInsensitiveContains($0) }
        if plannerMatches { plannerButton }
        ForEach(found) { LifeLaunchRow(entry: $0) }
        if !plannerMatches && found.isEmpty { ContentUnavailableView.search(text: search) }
    }

    var body: some View {
        #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
        let _ = FrameProbe.navigation?.evaluated("life")
        #endif
        NavigationStack {
            List {
                if words.isEmpty { browse } else { results }
            }
            #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
            .onAppear { FrameProbe.navigation?.appeared(1) }
            #endif
            .navigationTitle("Life")
            .searchable(text: $search, prompt: "Search all workspaces")
            .scrollDismissesKeyboard(.interactively)
            .orbitSheet(isPresented: $planner) {
                PlannerScreen().studioScope("Planner")
                    .modifier(DestinationCloseBar(close: { planner = false }))
            }
        }
    }
}

struct MissionsDestination: View {
    var body: some View {
        NavigationStack {
            AgentDesk()
                .pageIdentity("Agents")
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        NavigationLink {
                            NativeActivityCenter()
                        } label: { Label("Activity", systemImage: "waveform.path.ecg") }
                        .accessibilityIdentifier("missions.activity")
                        NavigationLink {
                            CrewControls()
                        } label: { Label("Permissions and limits", systemImage: "slider.horizontal.3") }
                        .accessibilityIdentifier("missions.controls")
                    }
                }
        }
    }
}

// Planner and Settings already own their navigation stacks.
private struct DestinationCloseBar: ViewModifier {
    let close: () -> Void
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button("Done", action: close).font(.headline).frame(minHeight: 44)
            }.padding(.horizontal).background(.bar)
        }
    }
}

struct ProfileDestination: View {
    let onLock: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var settings = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { ProfileInterview() } label: { Label("Personal information", systemImage: "person.crop.circle") }
                    NavigationLink { LifeSetup() } label: { Label("Friday Life Setup", systemImage: "sparkles") }
                }
                Section("Inbox") {
                    NavigationLink { NativeActivityCenter() } label: { Label("Activity and approvals", systemImage: "tray") }
                    ForEach(WorkspaceEntry.all.filter { [12, 58, 47].contains($0.id) }) { item in
                        NavigationLink { item.screen } label: { Label(item.title, systemImage: item.symbol) }
                    }
                }
                Section("Administration") {
                    Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
                        .accessibilityIdentifier("profile.settings")
                    NavigationLink { ConnectionCommandCenter() } label: { Label("Connections", systemImage: "network") }
                    NavigationLink { FridayAutonomyDesk() } label: { Label("Friday permissions", systemImage: "hand.raised") }
                    NavigationLink { VerificationCenter() } label: { Label("Setup and verification", systemImage: "checklist") }
                    NavigationLink { StabilityDesk() } label: { Label("Crash and stability reports", systemImage: "stethoscope") }
                    NavigationLink { LocalRecovery() } label: { Label("Backup and recovery", systemImage: "externaldrive") }
                }
                Button(role: .destructive, action: onLock) { Label("Lock Compass", systemImage: "lock") }
            }
            .privacySensitive()
            .navigationTitle("Profile")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }.accessibilityIdentifier("profile.close")
                }
            }
            .orbitSheet(isPresented: $settings) {
                SettingsScreen(onLock: onLock).studioScope("Settings")
                    .modifier(DestinationCloseBar(close: { settings = false }))
            }
        }
    }
}

/// Shared by the shipping scene and isolated simulator. Keep every tab's
/// navigation stack alive when another destination is selected.
struct CompassDestinations<Daily:View>: View {
    @Binding var tab:Int
    let order:[Int]
    let today:Daily
    let conversation:AnyView
    let onLock:()->Void
    @EnvironmentObject private var friday:LivingFriday
    @AppStorage("compass.shortcut") private var command = -1
    @State private var presented:CompassDestination?
    @Environment(\.pendingUniversalLink) private var requestedLink
    @Environment(\.scenePhase) private var scene

    private func navigate(_ destination: CompassDestination) {
        if let next = destination.primary {
            presented = nil
            if destination == .friday { friday.open() } else { tab = next }
        } else { presented = destination }
    }

    // Never displace an editor or infer approval from a website. Confirmation
    // matters for Friday in particular because auto-listen can be enabled.
    private var linkPrompt: Binding<UniversalLink?> {
        Binding(get: {
            guard scene == .active, presented == nil, friday.modalHosts.isEmpty,
                  !friday.menu, !friday.cinematic, !friday.keyboardReply else { return nil }
            return requestedLink.wrappedValue
        }, set: { requestedLink.wrappedValue = $0 })
    }

    var body:some View {
        #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
        let _ = FrameProbe.navigation?.evaluated("tabs")
        #endif
        TabView(selection:$tab) {
            ForEach(order,id:\.self) { index in
                switch index {
                case 0: today.studioScope("Home").tabItem { Label("Today",systemImage:"sun.horizon") }.tag(0)
                case 1: LifeDirectory().studioScope("Life").tabItem { Label("Life",systemImage:"square.grid.2x2") }.tag(1)
                case 2: FridayHome(conversation:conversation).studioScope("Assistant").tabItem { Label("Friday",systemImage:"sparkles") }.tag(2)
                case 3: MissionsDestination().studioScope("Missions").tabItem { Label("Missions",systemImage:"point.3.connected.trianglepath.dotted") }.tag(3)
                case 4: MoreScreen().studioScope("More").tabItem { Label("Search",systemImage:"magnifyingglass") }.tag(4)
                default: EmptyView()
                }
            }
        }
        .onChange(of:command,initial:true) { _,value in
            guard let destination = CompassDestination(rawValue:value) else { return }
            command = -1
            navigate(destination)
        }
        .alert(item:linkPrompt) { link in
            let detail = link.destination == .friday
                ? "Friday may start listening if automatic voice input is enabled."
                : "This link only opens the selected destination."
            return Alert(title:Text("Open \(link.destination.title)?"), message:Text(detail),
                         primaryButton:.default(Text("Open")) {
                             guard scene == .active else { return }
                             navigate(link.destination)
                         }, secondaryButton:.cancel())
        }
        .orbitSheet(item:$presented) { destination in
            switch destination {
            case .profile: ProfileDestination(onLock:onLock)
            case .settings: SettingsScreen(onLock:onLock).modifier(DestinationCloseBar { presented = nil })
            case .planner: PlannerScreen().modifier(DestinationCloseBar { presented = nil })
            case .inbox: NavigationStack { NativeActivityCenter().toolbar { Button("Done") { presented = nil } } }
            default: EmptyView()
            }
        }
        .modifier(FridayAccess(tab:$tab))
    }
}

struct TodayActions:View {
    @EnvironmentObject private var friday:LivingFriday
    @AppStorage("compass.shortcut") private var command = -1
    @Environment(\.dynamicTypeSize) private var type
    private var actions:some View {
        Group {
            Button { command = CompassDestination.profile.id } label: { Label("Profile",systemImage:"person.crop.circle") }.accessibilityIdentifier("today.profile")
            Button { command = CompassDestination.settings.id } label: { Label("Settings",systemImage:"gearshape") }.accessibilityIdentifier("today.settings")
            Button { friday.compose() } label: { Label("Ask Friday",systemImage:"text.bubble") }.accessibilityIdentifier("today.reply")
            Button { friday.menu = true } label: { Label("Friday commands",systemImage:"ellipsis.circle") }.accessibilityIdentifier("today.commands")
        }
        .frame(minWidth:44,minHeight:44)
    }
    var body:some View {
        if type.isAccessibilitySize {
            VStack(alignment:.leading) { actions }
        } else {
            HStack(spacing:6) { actions }.labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle)
        }
    }
}
