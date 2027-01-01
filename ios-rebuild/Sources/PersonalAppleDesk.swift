import SwiftUI
import UserNotifications

/// Uses iOS notification mirroring and user-exported data. Neither needs a
/// paired-app entitlement. A queued phone alert cannot prove wrist delivery.
struct PersonalAppleDesk:View {
    @ObservedObject private var alerts = AlertHub.shared
    @State private var result = ""
    @State private var waiting = false
    @AppStorage("personal.mirror.checked") private var last = 0.0
    var body:some View {
        CompassList("PersonalAppleDesk",["Mirror iPhone alerts", "Use existing Watch workouts", "Personal edition"]) {
            HStack(spacing:16) {
                Image(systemName:"iphone")
                Image(systemName:"arrow.right")
                Image(systemName:"applewatch")
                Text(last > 0 ? "Previously confirmed by you" : "Mirroring unconfirmed").font(.footnote)
            }.padding().compassCard().accessibilityElement(children:.combine)
            Section("Mirror iPhone alerts") {
                Text("In the iPhone Watch app, open Notifications and enable mirroring for Compass if listed. Wear and unlock your Watch. Start a test and lock the iPhone. iOS chooses which device receives it.")
                Button("Test in 10 seconds") {
                    waiting = true
                    Task {
                        defer { waiting = false }
                        await alerts.test()
                        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
                        if let request = pending.first(where: { $0.identifier.hasPrefix(AlertHub.prefix+"test.") }),
                           let trigger = request.trigger as? UNTimeIntervalNotificationTrigger,let fire = trigger.nextTriggerDate() {
                            result = "Queued on iPhone for "+fire.formatted(date:.omitted,time:.standard)+". Check the Watch."
                        } else { result = alerts.message.isEmpty ? "No test found in the iPhone queue." : alerts.message }
                    }
                }.disabled(waiting)
                if !result.isEmpty { Text(result).font(.callout) }
                Button("I received the test on my Watch") { last = Date().timeIntervalSince1970 }.disabled(result.isEmpty)
                if last > 0 {
                    LabeledContent("Last user confirmation",value:Date(timeIntervalSince1970:last).formatted())
                    Button("Clear confirmation") { last = 0 }
                }
                NavigationLink("Configure alerts and briefings") { NativeAlerts() }
            }.id("Mirror iPhone alerts")
            Section("Use existing Watch workouts") {
                Text("Export your data from Apple Health on iPhone. Extract export.xml in Files and review it before importing. This is a manual import.")
                NavigationLink("Review Apple Health XML") { HealthXMLImport() }
                NavigationLink("Project 365 and workouts") { VitalTraining() }
            }.id("Use existing Watch workouts")
            Section("Personal edition") {
                Text("The Personal package excludes the Watch companion, widgets, HealthKit and Live Activities. Mirrored notifications cannot provide a live heart-rate stream.")
            }.id("Personal edition")
        }.pageIdentity("PersonalAppleDesk").navigationTitle("Apple Watch options")
    }
}
