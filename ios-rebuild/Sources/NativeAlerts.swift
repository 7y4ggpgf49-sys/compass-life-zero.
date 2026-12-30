import SwiftUI
import ActivityKit
import UserNotifications

@MainActor final class AppleDevice: ObservableObject {
    static let shared = AppleDevice()
    @Published var token = ""
    @Published var status = ""
}

final class CompassNotificationsDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application:UIApplication,didFinishLaunchingWithOptions options:[UIApplication.LaunchOptionsKey:Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        AlertHub.register()
        return true
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification) async -> UNNotificationPresentationOptions {
        await AlertHub.shared.receive(notification,action:"")
        return notification.request.content.sound == nil ? [.banner,.list] : [.banner,.list,.sound]
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse) async {
        await AlertHub.shared.receive(response.notification,action:response.actionIdentifier)
    }
    func application(_ application:UIApplication,didRegisterForRemoteNotificationsWithDeviceToken deviceToken:Data) {
        AppleDevice.shared.token = deviceToken.map { String(format:"%02x",$0) }.joined()
        AppleDevice.shared.status = "Apple registered this device."
    }
    func application(_ application:UIApplication,didFailToRegisterForRemoteNotificationsWithError error: Error) {
        AppleDevice.shared.token = ""
        AppleDevice.shared.status = error.localizedDescription
    }
}

#if !PERSONAL_BUILD
private struct ApplePushPanel: View {
    @EnvironmentObject private var backend: CompassBackend
    @StateObject private var device = AppleDevice.shared
    @State private var due = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var message = ""
    @State private var approved = false
    private struct Receipt: Decodable { let id:String?; let removed:Bool? }

    var body: some View {
        CompassForm {
            Label(device.token.isEmpty ? "No remote device token" : "Device token available",systemImage:"antenna.radiowaves.left.and.right")
                .padding().compassCard()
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
            if !message.isEmpty { Text(message) }
        }.pageIdentity("ApplePushPanel").navigationTitle("Remote check-ins").disabled(busy)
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
#endif

struct NativeAlerts:View {
    @ObservedObject private var hub = AlertHub.shared
    @Environment(\.scenePhase) private var phase
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                access
                if !hub.message.isEmpty { Text(hub.message).font(.callout).accessibilityLabel(hub.message) }
                ForEach(hub.archive.approvals,id:\.self) { key in
                    VStack(alignment:.leading,spacing:10) {
                        Text("Complete this task?").font(.headline)
                        Text(hub.archive.history.first { $0.plan.original == key }?.plan.title ?? "Review task in Planner")
                        Button("Complete task") { Task { await hub.resolve(key,approve:true) } }
                        Button("Leave open") { Task { await hub.resolve(key,approve:false) } }
                    }.alertCard()
                }
                FocusTimerPanel()
                NavigationLink { AlertEditor() } label: {
                    Label("New reminder",systemImage:"plus.circle.fill")
                        .font(.headline).frame(maxWidth:.infinity).padding(15)
                        .foregroundStyle(Color.white).background(Atlas.accent,in:RoundedRectangle(cornerRadius:17)).fridayLens()
                }
                upcoming
                VStack(spacing:0) {
                    NavigationLink { AlertHistory() } label: { row("History · \(hub.unread) unread","clock.arrow.circlepath") }
                    Divider()
                    NavigationLink { AlertSourcesPanel() } label: { row("Briefings, tasks, bills and calendar","calendar.badge.clock") }
                    Divider()
                    NavigationLink { LocationReminders() } label: { row("Location reminders","location.circle") }
                    Divider()
                    NavigationLink { AlertSettings() } label: { row("Delivery, quiet hours and tests","slider.horizontal.3") }
                    #if !PERSONAL_BUILD
                    Divider()
                    NavigationLink { ApplePushPanel() } label: { row("Optional remote check-ins","icloud") }
                    #endif
                }.alertCard()
                Text("Ask Friday to “start a 25 minute focus timer” or “set a local reminder to stretch at 4 PM.” Confirm before it starts.").font(.callout).foregroundStyle(.secondary)
            }.padding().frame(maxWidth:680)
        }.background { CompassSky() }.tint(Atlas.accent).pageIdentity("NativeAlerts").navigationTitle("Focus and alerts")
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await hub.refresh() }
        .task(id:phase) { if phase == .active { await hub.refresh() } }
    }
    private var access:some View {
        VStack(alignment:.leading,spacing:10) {
            Label(hub.allowed ? "Local notifications enabled" : "Local notifications off",systemImage:hub.allowed ? "bell.badge.fill" : "bell.slash")
                .foregroundStyle(Atlas.accent).font(.headline)
            if !hub.allowed { Text("The timer can run without alerts. Allow notifications to receive reminders when Compass is closed.").font(.footnote) }
            if hub.permission == .notDetermined || hub.permission == .provisional {
                Button("Allow notifications") { Task { await hub.request() } }.buttonStyle(.bordered)
            } else {
                Link(hub.lockScreen ? "Manage Lock Screen delivery" : "Check Lock Screen access in Settings",destination:URL(string:UIApplication.openNotificationSettingsURLString)!)
            }
        }.alertCard()
    }
    private var upcoming:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Up next").font(.headline).fridayLens()
                Spacer()
                NavigationLink("Manage") { AlertSchedule() }
            }
            if hub.upcoming.isEmpty { Text("No timed alerts scheduled.").foregroundStyle(.secondary) }
            ForEach(hub.upcoming.prefix(4)) { plan in
                Divider()
                AlertRow(plan:plan)
            }
            if hub.deferred { Text("Only the nearest alerts fit. Open Compass regularly to refill the schedule.").font(.caption) }
        }.alertCard()
    }
    private func row(_ name:String,_ icon:String) -> some View {
        HStack {
            Label(name,systemImage:icon).multilineTextAlignment(.leading)
            Spacer()
            Image(systemName:"chevron.right").font(.caption).accessibilityHidden(true)
        }.padding(.vertical,14).frame(minHeight:48).contentShape(Rectangle())
    }
}

private extension View {
    func alertCard() -> some View {
        frame(maxWidth:.infinity,alignment:.leading).padding(16)
            .compassCard(20).fridayLens()
    }
}
private struct AlertRow:View {
    let plan:AlertPlan
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            Text(plan.kind.label).font(.caption.bold()).foregroundStyle(Atlas.accent)
            Text(verbatim:plan.title)
            Text(plan.date.formatted()).font(.footnote).foregroundStyle(.secondary)
        }.accessibilityElement(children:.combine)
    }
}

private struct AlertEditor:View {
    @ObservedObject private var hub = AlertHub.shared
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing:Bool
    @State private var title = ""
    @State private var date = Date().addingTimeInterval(3600)
    @State private var topic = ReminderTopic.general
    @AppStorage("saved.local.repeat") private var rule = AlertRepeat.once
    @State private var error = ""
    @State private var saving = false
    var body:some View {
        CompassForm("AlertEditor",["On this iPhone", "Other schedules"]) {
            Section("On this iPhone") {
                TextField("What should Compass remind you about?",text:$title,axis:.vertical).focused($editing)
                HStack {
                    ForEach([15,30,60],id:\.self) { delay in
                        Button("+\(delay) min") { date = Date().addingTimeInterval(Double(delay*60)) }
                            .accessibilityLabel("In \(delay) minutes")
                    }
                }.buttonStyle(.bordered)
                DatePicker("First alert",selection:$date,in:Date.now...)
                Picker("Open when tapped",selection:$topic) {
                    ForEach(ReminderTopic.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Text("Opens the selected workspace. No activity is logged automatically.").font(.caption)
                Picker("Repeat",selection:$rule) {
                    ForEach(AlertRepeat.allCases,id:\.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                let delivery = AlertPolicy.adjusted(date,hub.archive.prefs)
                VStack(alignment:.leading) {
                    Label(delivery == date ? "First alert" : "After quiet hours",systemImage:"bell.badge")
                    Text(delivery.formatted()).font(.headline)
                    if !title.isEmpty { Text(title).lineLimit(3) }
                }.padding().compassCard().fridayLens(.deadline)
                Button("Schedule reminder") {
                    editing = false
                    saving = true
                    Task {
                        defer { saving = false }
                        do { try await hub.remind(title:title,date:date,repeatRule:rule,topic:topic); title = ""; dismiss() }
                        catch { self.error = error.localizedDescription }
                    }
                }.disabled(saving || title.isEmpty)
                if !error.isEmpty { Text(error) }
            }.id("On this iPhone")
            Section("Other schedules") {
                NavigationLink("Apple Reminders and existing alerts") { NativeReminderScreen() }
                Text("Apple Reminders and older alerts keep their own notification settings.").font(.footnote)
            }.id("Other schedules")
        }.modifier(RememberEntry(key:"new-alert",active:true,value:Binding(get:{
            SavedEntry(name:title,details:"",date:date)
        },set:{ saved in title = saved.name; date = max(.now,saved.date ?? date) })))
        .pageIdentity("AlertEditor").navigationTitle("New reminder").scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Done") { editing = false } } }
    }
}

struct AlertSchedule:View {
    @ObservedObject private var hub = AlertHub.shared
    @State private var filter = ScheduleFilter.all
    var body:some View {
        CompassList("AlertSchedule",["Reminders and snoozes", "Upcoming on this device"]) {
            Picker("Show schedules",selection:$filter) {
                ForEach(ScheduleFilter.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented)
            Section("Reminders and snoozes") {
                ForEach(filter.visible(hub.archive.reminders)) { plan in
                    VStack(alignment:.leading) {
                        Text(verbatim:plan.title)
                        if let topic = plan.topic { Label(topic,systemImage:"arrow.up.forward.app").font(.caption) }
                        Text(plan.repeatRule.rawValue.capitalized + " · from " + plan.date.formatted()).font(.caption)
                        Button("Cancel schedule",role:.destructive) { Task { await hub.cancel(plan.id) } }
                    }
                }
            }.id("Reminders and snoozes")
            Section("Upcoming on this device") {
                ForEach(filter.visible(hub.upcoming)) { AlertRow(plan:$0) }
                Text("Daily and weekly reminders use iOS repeats when possible. Later starts and quiet hours use a rolling schedule. iOS allows up to 64 pending notifications per app. Opening Compass refreshes the next dates.").font(.caption)
            }.id("Upcoming on this device")
        }.pageIdentity("AlertSchedule").navigationTitle("Schedules")
    }
}

private struct AlertHistory:View {
    @ObservedObject private var hub = AlertHub.shared
    @State private var confirm = false
    @AppStorage("history.unread.only") private var unreadOnly = false
    @State private var query = ""
    var body:some View {
        CompassList {
            Toggle("Unread only · \(hub.unread)",isOn:$unreadOnly)
            let filtered = hub.archive.history.filter { (!unreadOnly || !$0.read) && (query.isEmpty || $0.plan.title.localizedCaseInsensitiveContains(query)) }
            if filtered.isEmpty { ContentUnavailableView("No matching alerts",systemImage:"bell.slash") }
            Section {
                Button("Mark all read") { hub.mark() }.disabled(hub.unread == 0)
                Button("Clear history",role:.destructive) { confirm = true }
                Text("Includes the latest 150 alerts seen by Compass. iOS can remove notifications before the app observes them.").font(.caption)
            }
            ForEach(filtered) { item in
                Button { hub.mark(item.id) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        if !item.read { Label("Unread",systemImage:"circle.fill").font(.caption).foregroundStyle(Atlas.accent) }
                        AlertRow(plan:item.plan)
                        if !item.action.isEmpty { Text(item.action).font(.caption) }
                    }
                }.buttonStyle(.plain)
            }
        }.searchable(text:$query,prompt:"Search alert titles").pageIdentity("AlertHistory").navigationTitle("Alert history")
        .confirmationDialog("Clear local alert history and delivered dashboard notifications?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Clear history",role:.destructive) { Task { await hub.clearHistory() } }
        }
    }
}

private struct AlertSettings:View {
    @ObservedObject private var hub = AlertHub.shared
    private func setting<T>(_ key:WritableKeyPath<AlertPreferences,T>) -> Binding<T> {
        Binding(get:{ hub.archive.prefs[keyPath:key] },set:{ value in
            var prefs = hub.archive.prefs
            prefs[keyPath:key] = value
            hub.update(prefs)
        })
    }
    private func time(_ key:WritableKeyPath<AlertPreferences,Int>) -> Binding<Date> {
        let minute = setting(key)
        let cal = Calendar.current
        return Binding(get:{
            cal.date(bySettingHour:minute.wrappedValue/60,minute:minute.wrappedValue%60,second:0,of:.now) ?? .now
        },set:{ date in minute.wrappedValue = cal.component(.hour,from:date)*60 + cal.component(.minute,from:date) })
    }
    var body:some View {
        CompassForm("AlertSettings",["Local delivery", "Quiet hours", "Check delivery"]) {
            Section("Local delivery") {
                ForEach([AlertKind.reminder,.focus,.location]) { kind in
                    Toggle(kind.label,isOn:Binding(get:{ hub.isEnabled(kind) },set:{ enabled in Task { await hub.setEnabled(kind,enabled) } }))
                }
                NavigationLink("Choose automatic alerts") { AlertSourcesPanel() }
                Toggle("Include private details in notifications",isOn:setting(\.previews))
                Toggle("Notification sound",isOn:setting(\.sound))
                Toggle("In-app haptics",isOn:setting(\.haptics))
                Toggle("App badge for observed unread alerts",isOn:setting(\.badge))
                Stepper("Snooze · \(hub.archive.prefs.snooze) min",value:setting(\.snooze),in:5...60,step:5)
                Text("iOS controls sounds and vibrations on the Lock Screen. Background delivery also depends on Focus and Scheduled Summary.").font(.footnote)
            }.id("Local delivery")
            Section("Quiet hours") {
                Toggle("Delay timed alerts",isOn:setting(\.quiet))
                if hub.archive.prefs.quiet {
                    let prefs = hub.archive.prefs
                    let minutes = prefs.quietMinutes
                    Gauge(value:Double(minutes),in:0...1440) {
                        Label("Quiet hours per day",systemImage:"moon.fill")
                    } currentValueLabel: {
                        Text("\(minutes / 60) h \(minutes % 60) min")
                    }.tint(.indigo)
                    DatePicker("From",selection:time(\.start),displayedComponents:.hourAndMinute)
                    DatePicker("Until",selection:time(\.end),displayedComponents:.hourAndMinute)
                    Text("Timed alerts wait until quiet hours end. Matching times disable the delay. Location crossings cannot be predicted, so location sounds stay off while this option is enabled. Older alerts and remote push are separate.").font(.caption)
                }
            }.id("Quiet hours")
            Section("Check delivery") {
                LabeledContent("Lock Screen",value:hub.lockScreen ? "Allowed" : "Off")
                LabeledContent("System sound",value:hub.soundsAvailable ? "Allowed" : "Off")
                Link("Open notification settings",destination:URL(string:UIApplication.openNotificationSettingsURLString)!)
                Button("Test local alert in 10 seconds") { Task { await hub.test() } }
                Button("Test in-app haptic") { hub.feedback() }.disabled(!hub.archive.prefs.haptics)
                Button("Refresh schedules") { Task { await hub.refresh() } }
                Text("Quiet hours also apply to test alerts.").font(.caption)
                if !hub.message.isEmpty { Text(hub.message) }
            }.id("Check delivery")
        }.pageIdentity("AlertSettings").navigationTitle("Alert settings")
    }
}
