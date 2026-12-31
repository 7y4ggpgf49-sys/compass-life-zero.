import Foundation

/// A projection of the authenticated mission book. Never stores a second queue.
struct NativeActivityQueue {
    var running = [CrewJob]()
    var pending = [CrewJob]()
    var approvals = [CrewJob]()
    var interrupted = [CrewJob]()
    var history = [CrewJob]()

    init(_ jobs: [CrewJob], reading: UUID?) {
        for job in jobs {
            switch job.state {
            case .queued where reading == job.id, .running: running.append(job)
            case .queued: pending.append(job)
            case .approval: approvals.append(job)
            case .blocked, .failed, .paused: interrupted.append(job)
            case .completed, .cancelled: history.append(job)
            }
        }
        pending.sort { $0.due < $1.due }
        history.sort { ($0.ended ?? .distantPast) > ($1.ended ?? .distantPast) }
    }

    /// A stale confirmation must not modify a new scope or a completed job.
    static func update(_ current: inout CrewJob, expected: CrewJob, cancel: Bool, now: Date) throws {
        guard current == expected, !current.terminal else { throw CrewFault.changed }
        if cancel {
            current.mark(.cancelled, "Cancelled from Activity", at: now)
        } else {
            guard current.state == .queued || current.state == .running else { throw CrewFault.changed }
            current.mark(.paused, "Paused from Activity", at: now)
        }
    }
}

#if os(iOS)
import SwiftUI
import SwiftData

struct NativeActivityCenter: View {
    private enum Scope: String, CaseIterable { case now = "Now", review = "Review", history = "History" }
    @State private var scope = Scope.now

    var body: some View {
        List {
            Picker("Activity", selection: $scope) {
                ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("activity.scope")

            if scope != .history { ActivityFriday(reviewOnly: scope == .review) }
            ActivityMissions(reviewOnly: scope == .review, history: scope == .history)
            if scope == .review { ActivityCheckpoints() }
            #if !PERSONAL_BUILD
            if scope != .history { ActivityWatch(reviewOnly: scope == .review) }
            #endif
            ActivityConnections(reviewOnly: scope == .review, history: scope == .history)
            if scope == .history { ActivityChanges() }
            else { ActivityBackground(reviewOnly: scope == .review) }
        }
        .navigationTitle("Activity")
        .privacySensitive()
    }
}

// Keep voice level updates out of the mission and history projections.
private struct ActivityFriday: View {
    let reviewOnly: Bool
    @EnvironmentObject private var entity: LivingFriday
    @EnvironmentObject private var voice: CompassVoice

    var body: some View {
        if !reviewOnly || entity.reviewMessage != nil {
            Section("Friday") {
                if !reviewOnly {
                    LabeledContent("Current activity", value: entity.presentation(voice).rawValue.capitalized)
                    if entity.busy { ProgressView("Request in progress") }
                    if voice.listening || voice.speaking {
                        Button(voice.listening ? "Stop listening" : "Stop speaking") { voice.stop() }
                    }
                }
                if let request = entity.reviewMessage {
                    Label("Approval requested", systemImage: "hand.raised")
                    Text(verbatim: request).textSelection(.enabled)
                    // The live conversation owns approvals, expiry and cancellation.
                    Button("Respond to Friday") { entity.compose() }.disabled(entity.busy)
                }
            }
        }
    }
}

private struct ActivityMissions: View {
    let reviewOnly: Bool
    let history: Bool
    @ObservedObject private var engine = MissionEngine.shared
    @State private var cancelling: CrewJob?
    @State private var resume = false

    var body: some View {
        let queue = NativeActivityQueue(engine.book.jobs, reading: engine.reading)
        Group {
            if !engine.loaded || !engine.notice.isEmpty {
                Section("Mission storage") {
                    if !engine.notice.isEmpty { Text(engine.notice) }
                    if !engine.loaded { Button("Reload saved missions") { engine.load() } }
                }
            }
            if engine.loaded {
                if history {
                    Section("Finished missions") {
                        if queue.history.isEmpty { Text("No completed or cancelled missions.") }
                        ForEach(queue.history) { job in row(job) }
                    }
                    Section("Mission decisions") {
                        if engine.book.audit.isEmpty { Text("No recorded decisions.") }
                        ForEach(engine.book.audit.reversed()) { event in
                            VStack(alignment: .leading) {
                                Text(verbatim: event.text)
                                Text(event.author + " · " + event.date.formatted()).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    if !reviewOnly { active(queue) }
                    if !queue.approvals.isEmpty {
                        Section("Review before running") { ForEach(queue.approvals) { job in row(job) } }
                    }
                    if !queue.interrupted.isEmpty {
                        Section("Paused, blocked or failed") { ForEach(queue.interrupted) { job in row(job) } }
                    }
                    if reviewOnly && queue.approvals.isEmpty && queue.interrupted.isEmpty {
                        Section("Mission review") { Text("No missions awaiting review.") }
                    }
                }
            }
        }
        .onAppear { engine.load() }
        .confirmationDialog("Cancel remaining steps?", isPresented: Binding(
            get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }
        ), titleVisibility: .visible, presenting: cancelling) { job in
            Button("Cancel mission", role: .destructive) { change(job, cancel: true) }
        } message: { job in Text(verbatim: job.objective + "\nSaved findings will remain available.") }
        .confirmationDialog("Allow local mission processing again?", isPresented: $resume, titleVisibility: .visible) {
            Button("Enable mission processing") { engine.stopAll(false) }
        } message: { Text("Paused missions still require individual review.") }
    }

    @ViewBuilder private func active(_ queue: NativeActivityQueue) -> some View {
        Section {
            if let role = engine.activeAI {
                ProgressView("Consulting " + (engine.book.role(role)?.name ?? "an agent"))
                Button("Cancel consultation", role: .destructive) { engine.haltAI() }
            }
            ForEach(queue.running) { job in row(job) }
            if queue.running.isEmpty && engine.activeAI == nil {
                Text("No local missions or agent consultations running.").foregroundStyle(.secondary)
            }
            if engine.book.stop {
                Button("Review resuming local missions") { resume = true }
            } else {
                Button("Stop all local missions", role: .destructive) { engine.stopAll(true) }
            }
            NavigationLink("Mission Control") { AgentDesk() }
        } header: { Text("Running") }
          footer: { Text("Stopping local work preserves saved results. Manage independent server schedules separately.") }
        Section("Queued missions") {
            if queue.pending.isEmpty { Text("No missions queued.") }
            ForEach(queue.pending) { job in row(job) }
        }
    }

    private func change(_ job: CrewJob, cancel: Bool) {
        engine.edit(job.id) { try NativeActivityQueue.update(&$0, expected: job, cancel: cancel, now: .now) }
    }

    private func row(_ job: CrewJob) -> some View {
        NavigationLink { CrewReview(id: job.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: job.objective).font(.headline).lineLimit(3)
                if engine.reading == job.id && job.state == .queued {
                    ProgressView("Verifying local records")
                } else {
                    Text(job.state.rawValue.capitalized)
                }
                if let end = job.ended { Text(end.formatted()).font(.caption) }
                if job.state == .queued {
                    Text("Scheduled " + job.due.formatted()).font(.caption)
                    if let id = job.dependency,
                       engine.book.jobs.first(where: { $0.id == id })?.state != .completed {
                        Label("Waiting for another mission", systemImage: "link").font(.footnote)
                    }
                }
                if !job.team.isEmpty {
                    ProgressView(value: Double(job.findings.count), total: Double(job.team.count)) {
                        Text("\(job.findings.count) of \(job.team.count) local readbacks").font(.caption)
                    }
                }
                if job.state == .failed || job.state == .blocked || job.state == .paused {
                    if let last = job.log.last { Text(verbatim: last.text).font(.footnote) }
                    Text("Review scope and retry").font(.subheadline).foregroundStyle(.tint)
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !job.terminal {
                Button("Cancel", role: .destructive) { cancelling = job }
            }
            if job.state == .queued || job.state == .running {
                Button("Pause") { change(job, cancel: false) }.tint(.orange)
            }
        }
    }
}

private struct ActivityCheckpoints: View {
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Mission progress" },
           sort: \DailyRecord.created, order: .reverse) private var checkpoints: [DailyRecord]
    var body: some View { MissionRecoveryList(records: checkpoints) }
}

#if !PERSONAL_BUILD
private struct ActivityWatch: View {
    let reviewOnly: Bool
    @EnvironmentObject private var watch: CompassWatchBridge
    @ObservedObject private var inbox = WristInbox.shared

    var body: some View {
        if !reviewOnly || !watch.requests.isEmpty || !inbox.messages.isEmpty || !inbox.status.isEmpty {
            Section("Apple Watch") {
                if !reviewOnly {
                    LabeledContent("Live messaging", value: watch.isReachable ? "Reachable" : "Unavailable now")
                    Text(watch.lastMessage).font(.footnote)
                }
                if !inbox.status.isEmpty { Text(inbox.status) }
                LabeledContent("Completion requests", value: String(watch.requests.count))
                LabeledContent("Inbox messages", value: String(inbox.messages.count))
                NavigationLink("Review Watch requests") { NativeWatchScreen() }
            }
        }
    }
}
#endif

private struct ActivityConnections: View {
    let reviewOnly: Bool
    let history: Bool
    @ObservedObject private var links = ConnectionEngine.shared
    @ObservedObject private var vault = CompassNativeVaultSync.shared
    @AppStorage("recovery.pause.synchronization") private var paused = false
    @EnvironmentObject private var api: CompassBackend
    @State private var resume = false

    private var failed: [ConnectionEvidence] {
        ConnectionAdapter.allCases.compactMap { links.latest($0) }.filter(\.failed)
    }

    var body: some View {
        if history {
            Section("Connection checks") {
                if links.ledger.records.isEmpty { Text("No saved checks for this connection.") }
                ForEach(links.ledger.records.reversed()) { check in evidence(check) }
            }
        } else {
            if !reviewOnly || vault.review != nil || vault.queued || paused { synchronization }
            Section("Connections") {
                if !reviewOnly {
                    LabeledContent("Network", value: links.network)
                    if links.running {
                        ProgressView("Checking server access")
                        Button("Cancel automatic check", role: .destructive) { links.stop() }
                    }
                    if let server = links.latest(.server) {
                        if !server.failed { evidence(server) }
                    } else {
                        Text(api.isConfigured ? "No saved server check." : "Server setup required.")
                    }
                }
                if !links.notice.isEmpty { Text(links.notice) }
                ForEach(failed) { check in evidence(check) }
                if links.ledger.needsReview {
                    Text("Automatic checks need review. Check sign-in before retrying.")
                }
                NavigationLink("Test or retry connections") { LiveAccess() }
                NavigationLink("All connections and permissions") { ConnectionCommandCenter() }
            }
        }
    }

    private var synchronization: some View {
        Section("Encrypted sync") {
            if vault.syncing { ProgressView("Synchronizing saved records") }
            if vault.review != nil { Label("Resolve conflicting records", systemImage: "arrow.triangle.branch") }
            else if vault.queued && !vault.syncing { Label("Retry pending", systemImage: "clock") }
            if paused { Label("Scheduled sync paused", systemImage: "pause.circle") }
            if let last = vault.lastSync { LabeledContent("Last sync", value: last.formatted()) }
            Text(vault.message).font(.footnote)
            // The vault screen owns account, key and conflict validation.
            // Never replay another account’s queued intent from the activity view.
            NavigationLink(vault.review != nil ? "Review conflicts" :
                            (vault.queued ? "Review settings and retry sync" : "Sync settings")) {
                NativeVaultSettingsScreen()
            }
            if paused {
                Button("Resume scheduled synchronization") { resume = true }
                    .confirmationDialog("Resume previously authorized synchronization and connection checks?", isPresented: $resume, titleVisibility: .visible) {
                        Button("Resume") { Stability.pause(.synchronization, false) }
                    }
            } else {
                Button("Pause scheduled sync and checks") { Stability.pause(.synchronization, true) }
            }
        }
    }

    private func evidence(_ record: ConnectionEvidence) -> some View {
        NavigationLink { ConnectionDetail(adapter: record.adapter) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(record.adapter.title, systemImage: record.failed ? "exclamationmark.triangle" :
                      (record.passed ? "checkmark.circle" : "questionmark.circle"))
                Text(verbatim: record.summary).font(.subheadline)
                Text((record.automatic ? "Automatic" : "Manual") + " · " + record.when.formatted())
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ActivityBackground: View {
    let reviewOnly: Bool
    @ObservedObject private var recovery = WorkflowRecovery.shared
    @ObservedObject private var vault = CompassNativeVaultSync.shared
    @ObservedObject private var missions = MissionEngine.shared
    @AppStorage("compass.sync.backgroundStatus") private var backgroundResult = ""
    @AppStorage("routine.refresh.status") private var lastCheck = ""
    @AppStorage("routine.refresh.error") private var failure = ""
    @AppStorage("recovery.pause.automation") private var paused = false
    @AppStorage("recovery.pause.synchronization") private var syncPaused = false
    @AppStorage("compass.pauseRoutines") private var routinePause = false
    @Query(sort: \CompassRoutine.next) private var routines: [CompassRoutine]

    var body: some View {
        if !reviewOnly {
            Section {
                if paused { Label("Automatic runs paused", systemImage: "pause.circle") }
                LabeledContent("Mission refresh", value: missions.loaded
                    ? (!paused && missions.needsRefresh ? "Eligible" : "Inactive") : "Unknown")
                LabeledContent("Vault refresh", value: !paused && !syncPaused && vault.backgroundEnabled
                    ? "Enabled" : "Inactive")
                if !backgroundResult.isEmpty { Text(backgroundResult).font(.footnote) }
                if !lastCheck.isEmpty { LabeledContent("Routine check", value: lastCheck) }
                NavigationLink("Scheduled server operations") { AutomationControls() }
                NavigationLink("Mission limits and permissions") { CrewControls() }.disabled(!missions.loaded)
                NavigationLink("Friday and automation permissions") { FridayAutonomyDesk() }
            } header: { Text("Background activity") }
              footer: { Text("iOS chooses when to refresh. Server schedules run independently.") }
            Section("Upcoming routines") {
                if routinePause { Label("Routines paused", systemImage: "pause.circle") }
                ForEach(routines.filter { !$0.paused && $0.manualOnly != true }) { routine in
                    VStack(alignment: .leading) {
                        Text(verbatim: routine.title)
                        Text("Next scheduled " + routine.next.formatted()).font(.caption)
                        if RoutineRefresh.allowed.contains(routine.id.uuidString) {
                            Text("Background refresh authorized").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink("Manage routines") { RoutineDesk() }
            }
        }
        if !failure.isEmpty || !recovery.notice.isEmpty || !recovery.delays.isEmpty || reviewOnly {
            Section("Workflow recovery") {
                if !failure.isEmpty { Text(failure) }
                if !recovery.notice.isEmpty { Text(recovery.notice) }
                ForEach(recovery.delays.keys.sorted(), id: \.self) { key in
                    if let attempt = recovery.delays[key] {
                        VStack(alignment: .leading) {
                            Text(verbatim: routines.first { $0.id.uuidString == key }?.title ?? key)
                            Text(attempt.needsReview ? "Manual review required" :
                                 (attempt.failures == 0 ? "Retry requested" :
                                    "\(attempt.failures) failures · eligible after " + attempt.next.formatted()))
                                .font(.caption)
                        }
                    }
                }
                NavigationLink("Review and resume eligible retries") { WorkflowRecoveryDesk() }
            }
        }
    }
}

private struct ActivityChanges: View {
    @Query(filter: #Predicate<DailyRecord> {
        $0.category == "Friday actions" || $0.category == "Friday approval"
    }, sort: \DailyRecord.created, order: .reverse) private var changes: [DailyRecord]
    @Query(sort: \CompassRoutine.next) private var routines: [CompassRoutine]
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Mission report" },
           sort: \DailyRecord.created, order: .reverse) private var reports: [DailyRecord]

    var body: some View {
        Section("Saved specialist reports") {
            ForEach(reports) { item in
                DisclosureGroup(item.created.formatted()) {
                    Text(verbatim: item.note).textSelection(.enabled)
                }
            }
            NavigationLink("Reports and specialist tools") { SpecialistDesk() }
        }
        Section("Friday changes") {
            NavigationLink("Decision history") { FridayDecisionDesk() }
            NavigationLink("Memory revisions") { FridayMemoryDesk() }
            if changes.isEmpty { Text("No recorded Friday changes.") }
            ForEach(changes) { item in
                DisclosureGroup {
                    Text(verbatim: item.note).textSelection(.enabled)
                } label: {
                    VStack(alignment: .leading) {
                        Text(item.category == "Friday approval" ? "Approved action" : "Independent action")
                        Text("\(item.amount) changes · " + item.created.formatted()).font(.caption)
                    }
                }
            }
        }
        Section("Recorded routine runs") {
            if !routines.contains(where: { !$0.history.isEmpty }) { Text("No recorded runs.") }
            ForEach(routines.filter { !$0.history.isEmpty }) { routine in
                DisclosureGroup(routine.title) {
                    let dates = routine.history.sorted(by: >)
                    ForEach(dates.indices, id: \.self) { index in Text(dates[index].formatted()) }
                }
            }
        }
    }
}
#endif
