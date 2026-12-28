import SwiftUI
import Contacts
import EventKit
import AVFoundation
import Speech
import UIKit
import HealthKit
import UserNotifications

struct CompassPermissionManagementView: View {
    @Environment(\.openURL) private var openURL
    @State private var refreshedAt = Date.now
    @State private var notificationStatus = "Checking…"
    @State private var healthStatus = "Check in Apple Health"

    private var contactsStatus: String {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized: return "Allowed"
        case .denied: return "Denied in iOS Settings"
        case .restricted: return "Restricted by device policy"
        case .notDetermined: return "Not requested"
        @unknown default: return "Unknown"
        }
    }

    private var calendarStatus: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return "Full access"
        case .writeOnly: return "Write-only access"
        case .denied: return "Denied in iOS Settings"
        case .restricted: return "Restricted by device policy"
        case .notDetermined: return "Not requested"
        @unknown default: return "Unknown"
        }
    }

    private var microphoneStatus: String {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted: return "Allowed"
        case .denied: return "Denied in iOS Settings"
        case .undetermined: return "Not requested"
        @unknown default: return "Unknown"
        }
    }

    private var speechStatus: String {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return "Allowed"
        case .denied: return "Denied in iOS Settings"
        case .restricted: return "Restricted by device policy"
        case .notDetermined: return "Not requested"
        @unknown default: return "Unknown"
        }
    }

    var body: some View {
        List {
            Section("Permission status") {
                LabeledContent("Contacts", value: contactsStatus)
                LabeledContent("Apple Calendar", value: calendarStatus)
                LabeledContent("Microphone", value: microphoneStatus)
                LabeledContent("Speech recognition", value: speechStatus)
                LabeledContent("Apple Health", value: healthStatus)
                LabeledContent("Notifications", value: notificationStatus)
                Text("Status refreshed \(refreshedAt.formatted(date: .abbreviated, time: .shortened)).")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Refresh permission status") { Task { await refreshStatuses() } }
            }
            Section("Manage access") {
                Button {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                } label: {
                    Label("Open Compass settings in iOS", systemImage: "gear")
                }
                Text("Some permissions are managed in the Health app or in the individual Apple service settings. Compass requests access when you open the related feature and choose its permission action.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Text("Compass does not request permissions in the background. Denying access leaves local workspaces available, but disables the connected feature that needs the permission.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Device permissions")
        .task { await refreshStatuses() }
    }

    @MainActor
    private func refreshStatuses() async {
        refreshedAt = .now
        healthStatus = HKHealthStore.isHealthDataAvailable()
            ? "Available. Read access is private to Apple Health."
            : "Unavailable on this device."
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized: notificationStatus = "Allowed"
        case .denied: notificationStatus = "Denied in iOS Settings"
        case .notDetermined: notificationStatus = "Not requested"
        case .provisional: notificationStatus = "Provisional"
        case .ephemeral: notificationStatus = "Temporary"
        @unknown default: notificationStatus = "Unknown"
        }
    }
}
