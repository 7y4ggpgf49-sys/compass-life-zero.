import SwiftUI
import EventKit
import UserNotifications

struct ConnectionCommandCenter:View {
    @EnvironmentObject private var api:CompassBackend
    @ObservedObject private var engine = ConnectionEngine.shared
    @ObservedObject private var sync = CompassNativeVaultSync.shared
    @AppStorage("recovery.pause.synchronization") private var paused = false
    @Environment(\.scenePhase) private var phase
    @State private var query = ""
    @State private var failures = false
    @State private var confirmPause = false
    @State private var permissions = [ConnectionAdapter:String]()
    private var results:[ConnectionAdapter] {
        ConnectionAdapter.allCases.filter { item in
            (!failures || engine.latest(item)?.failed == true) &&
            (query.isEmpty || [item.title,item.capabilities,item.requirement].joined(separator:" ").localizedCaseInsensitiveContains(query))
        }
    }
    private var report:String {
        let lines = engine.ledger.records.reversed().map { record in
            [record.when.ISO8601Format(),"Build "+record.build,record.adapter.id,record.automatic ? "Automatic" : "Manual",record.summary].joined(separator:" · ")
        }
        return (["Compass · connection checks",engine.network,"Only explicit remote check results. No private records."]+lines).joined(separator:"\n")
    }
    private func access(_ type:EKEntityType) -> String {
        switch EKEventStore.authorizationStatus(for:type) {
        case .fullAccess:return "Full access"
        case .writeOnly:return "Write only"
        case .notDetermined:return "Not requested"
        default:return "Denied or restricted"
        }
    }
    @MainActor private func refresh() async {
        guard phase == .active else { return }
        engine.load(api)
        permissions[.calendar] = access(.event)
        permissions[.reminders] = access(.reminder)
        let notifications = await UNUserNotificationCenter.current().notificationSettings()
        switch notifications.authorizationStatus {
        case .authorized:permissions[.notifications] = "Allowed"
        case .notDetermined:permissions[.notifications] = "Not requested"
        case .denied:permissions[.notifications] = "Denied"
        default:permissions[.notifications] = "Limited"
        }
    }
    var body:some View {
        List {
            if query.isEmpty && !failures {
                maintenance
                vault
            }
            Section("Integration library") {
                Toggle("Latest check failed",isOn:$failures)
                ForEach(results) { adapter in
                    NavigationLink {
                        ConnectionDetail(adapter:adapter)
                    } label: {
                        VStack(alignment:.leading,spacing:5) {
                            Text(adapter.title).font(.headline)
                            Text(adapter.coverage).font(.caption).foregroundStyle(.secondary)
                            if let access = permissions[adapter] { Text("Permission · "+access).font(.caption) }
                            if let check = engine.latest(adapter) {
                                Text(check.summary).font(.footnote)
                                Text(check.when,style:.relative).font(.caption)
                            } else if adapter.probe != nil { Text("No recorded live check").font(.caption) }
                        }
                    }
                }
                if results.isEmpty { Text("No matching connections") }
            }
            Section("Private diagnostics") {
                Text("Share only technical checks. Account names, provider responses, credentials and personal content are excluded.").font(.footnote)
                ShareLink("Share check history",item:report).disabled(engine.ledger.records.isEmpty)
            }
        }
        .navigationTitle("Connections")
        .searchable(text:$query,prompt:"Service or capability")
        .task(id:phase) { await refresh() }
        .refreshable { await refresh() }
        .confirmationDialog("Resume scheduled synchronization?",isPresented:$confirmPause,titleVisibility:.visible) {
            Button("Resume previously authorized sync") { Stability.pause(.synchronization,false) }
        }
    }
    private var maintenance:some View {
        Section("Connection health") {
            LabeledContent("Network",value:engine.network)
            if !engine.notice.isEmpty { Text(engine.notice) }
            if engine.running { ProgressView("Verifying private server") }
            Toggle("Automatic private server checks",isOn:Binding(get:{engine.ledger.automatic},set:{engine.setAutomatic($0,api:api)}))
                .disabled(!api.isConfigured || paused)
            Text("Checks authenticated status on unlock or network return when due, at most every six hours after success. Up to three delayed retries. No AI generation, bank reads or messages.").font(.caption)
            if engine.ledger.automatic {
                Toggle("Also check Groq model availability",isOn:Binding(get:{engine.ledger.includeCatalog},set:{engine.setCatalog($0,api:api)}))
                    .disabled(paused)
                Text("Uses a model discovery request after successful server checks. Leaves your selected model unchanged.").font(.caption)
            }
            if engine.ledger.needsReview {
                Text("Automatic retries stopped. Review sign-in and manually retest the private server.")
            } else if engine.ledger.automatic,let next = engine.ledger.nextAttempt {
                LabeledContent("Next eligible check",value:next.formatted())
            }
            NavigationLink("Run or retry live checks") { LiveAccess() }
            NavigationLink("Permissions and device access") { PermissionDesk() }
            NavigationLink("Action permissions") { FridayAutonomyDesk() }
        }
    }
    private var vault:some View {
        Section("Encrypted sync") {
            if sync.syncing { ProgressView("Syncing") }
            if let date = sync.lastSync { LabeledContent("Last sync",value:date.formatted()) }
            if sync.review != nil { Label("Conflict review required",systemImage:"arrow.triangle.branch") }
            else if sync.queued { Label("Pending retry",systemImage:"clock") }
            Text(sync.message).font(.footnote).privacySensitive()
            NavigationLink("Sync now, configure or review conflicts") { NativeVaultSettingsScreen() }
            if paused { Button("Resume synchronization") { confirmPause = true } }
            else { Button("Pause synchronization",role:.destructive) { Stability.pause(.synchronization,true) } }
            Text("Pauses vault synchronization and automatic connection checks. Manual connection tests and separate provider actions remain available.").font(.caption)
        }
    }
}

struct ConnectionDetail:View {
    let adapter:ConnectionAdapter
    @ObservedObject private var engine = ConnectionEngine.shared
    var body:some View {
        List {
            Section(adapter.coverage) {
                Text(adapter.requirement)
                Text(adapter.capabilities).font(.footnote)
                manage
            }
            Section("Verification") {
                Text(adapter.test)
                if adapter.probe != nil {
                    NavigationLink("Check access or repair with Friday") { LiveAccess() }
                    if let last = engine.ledger.successes[adapter.id] { LabeledContent("Last verified check",value:last.formatted()) }
                } else {
                    Text("Verify on your device. Permission alone does not confirm successful synchronization.").font(.caption)
                }
            }
            if let latest = engine.latest(adapter) {
                Section("Recorded checks") {
                    if latest.when.timeIntervalSinceNow < -86400 { Text("Older than a day. Retest before relying on this result.") }
                    ForEach(engine.ledger.records.reversed().filter { $0.adapter == adapter }) { check in
                        VStack(alignment:.leading) {
                            Text(check.summary).font(.footnote)
                            Text(check.when.formatted()+" · Build "+check.build+(check.automatic ? " · Automatic" : " · Manual")).font(.caption)
                        }
                    }
                }
            }
        }.navigationTitle(adapter.title)
    }
    @ViewBuilder private var manage:some View {
        switch adapter {
        case .gmail,.googleCalendar:
            NavigationLink("Google consent and revocation") { GoogleConsentView(service:adapter == .gmail ? "gmail" : "calendar") }
            NavigationLink("Google tools") { GoogleDesk() }
        case .server,.catalog,.generation,.backup:
            NavigationLink("Server credentials and provider settings") { NativeBackendSettingsScreen() }
        case .cloud:NavigationLink("Sign-in and session recovery") { CloudDesk() }
        case .vault:NavigationLink("Review synchronization") { NativeVaultSettingsScreen() }
        case .calendar:NavigationLink("Calendar") { NativeCalendarScreen() }
        case .reminders:NavigationLink("Reminders") { NativeReminderScreen() }
        case .notifications:NavigationLink("Focus and alerts") { NativeAlerts() }
        case .bank:NavigationLink("Link or reconcile accounts") { BankDesk() }
        case .credit:NavigationLink("Manual readings") { CreditLog() }
        case .health:
            #if !PERSONAL_BUILD
            NavigationLink("HealthKit") { NativeHealthScreen() }
            #endif
            NavigationLink("Import Apple Health export") { HealthXMLImport() }
        case .watch:
            #if !PERSONAL_BUILD
            NavigationLink("Watch dashboard") { NativeWatchScreen() }
            #endif
            NavigationLink("Watch options") { PersonalAppleDesk() }
        case .notes,.files:NavigationLink("Open Studio") { NativeStudio() }
        case .contacts:NavigationLink("Open messaging tools") { MessageDesk() }
        case .location:NavigationLink("Manage location reminders") { LocationReminders() }
        case .shortcuts:NavigationLink("Set up Siri") { FridayLaunchSettings() }
        case .googleTasks,.microsoft:Text("There is no direct sign-in for this integration in this build.").font(.footnote)
        }
    }
}
