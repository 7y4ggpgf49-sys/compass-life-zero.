import SwiftUI
import ActivityKit
import UserNotifications

@MainActor final class AppleDevice: ObservableObject {
    static let shared = AppleDevice()
    @Published var token = ""
    @Published var status = ""
}

final class CompassNotificationsDelegate: NSObject, UIApplicationDelegate {
    func application(_ application:UIApplication,didRegisterForRemoteNotificationsWithDeviceToken deviceToken:Data) {
        AppleDevice.shared.token = deviceToken.map { String(format:"%02x",$0) }.joined()
        AppleDevice.shared.status = "Apple registered this device."
    }
    func application(_ application:UIApplication,didFailToRegisterForRemoteNotificationsWithError error: Error) {
        AppleDevice.shared.token = ""
        AppleDevice.shared.status = error.localizedDescription
    }
}

struct NativeAlerts: View {
    @EnvironmentObject private var backend: CompassBackend
    @StateObject private var device = AppleDevice.shared
    @State private var minutes = 25
    @State private var due = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var message = ""
    @State private var approved = false
    private struct Receipt: Decodable { let id:String?; let removed:Bool? }

    var body: some View {
        Form {
            #if PERSONAL_BUILD
            Text("Choose Personal Plus for Live Activities and Apple push notifications.")
            #else
            Section("Lock Screen focus timer") {
                Stepper("\(minutes) minutes",value:$minutes,in:1...180)
                Button("Start Live Activity") { Task { await focus(start:true) } }
                Button("End timer") { Task { await focus(start:false) } }
                Text("Only a timer appears on your Lock Screen. No task details are shown.")
            }
            Section("Apple push check-in") {
                Button("Register with Apple") {
                    Task {
                        do {
                            guard try await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]) else {
                                device.status = "Allow notifications in Settings."; return
                            }
                            UIApplication.shared.registerForRemoteNotifications()
                        } catch { device.status = error.localizedDescription }
                    }
                }
                if !device.status.isEmpty { Text(device.status) }
                DatePicker("Check-in",selection:$due,in:Date.now...Date.now.addingTimeInterval(30*86400))
                Button("Schedule check-in") { approved = true }.disabled(device.token.isEmpty)
                Button("Remove device and cancel pending check-ins",role:.destructive) {
                    Task { await send(remove:true) }
                }.disabled(device.token.isEmpty)
                Text("The authorized server needs Apple push credentials for this bundle. Delivery time depends on connectivity and iOS.").font(.footnote)
            }
            .confirmationDialog("Send this device’s push token and time to \(backend.baseURL)?",isPresented:$approved,titleVisibility:.visible) {
                Button("Schedule generic alert") { Task { await send(remove:false) } }
            }
            #endif
            if !message.isEmpty { Text(message) }
        }.navigationTitle("Focus and alerts").disabled(busy)
    }

    private func focus(start:Bool) async {
        busy = true
        defer { busy = false }
        for current in Activity<FocusAttributes>.activities { await current.end(nil,dismissalPolicy:.immediate) }
        guard start else { message = "Timer ended."; return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { message = "Enable Live Activities in Settings."; return }
        do {
            let now = Date(), end = now.addingTimeInterval(Double(minutes)*60)
            let state = FocusAttributes.ContentState(end:end)
            _ = try Activity.request(attributes:FocusAttributes(started:now),content:ActivityContent(state:state,staleDate:end),pushType:nil)
            message = "Focus ends " + end.formatted()
        } catch { message = error.localizedDescription }
    }
    private func send(remove:Bool) async {
        busy = true
        defer { busy = false }
        do {
            let response: Receipt = try await backend.post(remove ? "/apple/remove" : "/apple/remind",body:[
                "device":device.token,"bundle":Bundle.main.bundleIdentifier ?? "","due":due.ISO8601Format()
            ])
            guard remove ? response.removed == true : response.id != nil else { throw URLError(.badServerResponse) }
            message = remove ? "Registration removed." : "Scheduled on the server."
        } catch { message = error.localizedDescription }
    }
}
