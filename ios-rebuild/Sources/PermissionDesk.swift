import AVFoundation
import EventKit
import LocalAuthentication
import Speech
import SwiftUI
import UserNotifications

struct PermissionDesk: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.scenePhase) private var phase
    @StateObject private var location = ReminderLocation()
    @State private var notifications = "Checking"
    @State private var microphone = ""
    @State private var speech = ""
    @State private var events = ""
    @State private var reminders = ""
    @State private var authentication = false
    @State private var refreshID = UUID()
    @State private var offline = false
    @State private var backupResult = ""
    @State private var testing = false
    @State private var irish = false
    @Environment(\.openURL) private var open
    var body: some View {
        CompassForm("PermissionDesk",["Device permissions", "Readiness"]) {
            NavigationLink("Crash and stability") { StabilityDesk() }
            NavigationLink("Account security and privacy") { AccountSecurity() }
            Button("Reload device capabilities") { refreshID = UUID() }
            Text("App updates require installing a new signed build.").font(.caption)
            NavigationLink("Daily briefing") { NativeDailyBriefingScreen() }
            Section("Device permissions") {
                LabeledContent("Microphone",value: microphone)
                LabeledContent("Speech recognition",value: speech)
                LabeledContent("Calendar",value: events)
                LabeledContent("Reminders",value: reminders)
                LabeledContent("Notifications",value: notifications)
                NavigationLink { LocationReminders() } label: {
                    LabeledContent("Location reminders", value: location.label)
                }
                Button("Open iOS permissions") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { open(url) }
                }
            }.id("Device permissions")
            Section("Readiness") {
                LabeledContent("On-device dictation",value: offline ? "Supported" : "Unavailable")
                LabeledContent("Irish English voice",value: irish ? "Available" : "Fallback")
                LabeledContent("Device authentication",value: authentication ? "Available" : "Unavailable")
                LabeledContent("Vault recovery key",value: CompassKeychain.readRecoveryKey() == nil ? "Missing" : "Stored")
                LabeledContent("Backend credentials",value: backend.isConfigured ? "Stored" : "Missing")
                ShareLink("Export technical readiness report",item:report)
                Button("Check backend now") { Task { await backend.refreshStatus() } }.disabled(!backend.isConfigured)
                Text(backend.connectionMessage)
                Button("Send test greeting to free backup") { Task { await testBackup() } }.disabled(testing || backend.status?.freeBackup != true)
                Text(backupResult)
                Text("Capability checks do not verify a recording, cloud backup or model reply.").font(.caption)
            }.id("Readiness")
        }.pageIdentity("PermissionDesk").navigationTitle("Permissions")
        .onChange(of:phase) { _,new in if new == .active { refreshID = UUID() } }
        .task(id: refreshID) {
            guard phase == .active else { return }
            location.refresh()
            authentication = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication,error: nil)
            let record = AVAudioApplication.shared.recordPermission
            microphone = record == .granted ? "Allowed" : record == .undetermined ? "Not requested" : "Denied"
            let recognition = SFSpeechRecognizer.authorizationStatus()
            speech = recognition == .authorized ? "Allowed" : recognition == .notDetermined ? "Not requested" : "Denied or restricted"
            events = access(.event)
            reminders = access(.reminder)
            offline = SFSpeechRecognizer()?.supportsOnDeviceRecognition == true
            irish = AVSpeechSynthesisVoice.speechVoices().contains { $0.language == "en-IE" }
            let permission = await UNUserNotificationCenter.current().notificationSettings()
            switch permission.authorizationStatus {
            case .authorized: notifications = "Allowed"
            case .notDetermined: notifications = "Not requested"
            case .denied: notifications = "Denied"
            default: notifications = "Limited"
            }
        }
    }

    private func testBackup() async {
        guard !testing else { return }
        testing = true
        defer { testing = false }
        do {
            let reply: CompassChatReply = try await backend.post("/chat/backup",body:["question":"Reply hello.","confirm":"SEND QUESTION TO FREE BACKUP"])
            backupResult = "Provider reply • " + String(reply.answer.prefix(160))
        } catch { backupResult = error.localizedDescription }
    }
    private var report: String {
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "?"
        return """
        Compass \(version) • \(Date.now.formatted())
        iOS \(UIDevice.current.systemVersion)
        Microphone \(microphone) • Speech \(speech) • Local dictation \(offline)
        Calendar \(events) • Reminders \(reminders) • Notifications \(notifications)
        Device authentication available \(authentication)
        Backend credentials stored \(backend.isConfigured)
        Recovery key stored \(CompassKeychain.readRecoveryKey() != nil)
        Permission snapshot only. Service access and backup validity are separate checks.
        """
    }
    private func access(_ entity: EKEntityType) -> String {
        switch EKEventStore.authorizationStatus(for: entity) {
        case .fullAccess: return "Full"
        case .writeOnly: return "Write only"
        case .notDetermined: return "Not requested"
        default: return "Denied or restricted"
        }
    }
}
