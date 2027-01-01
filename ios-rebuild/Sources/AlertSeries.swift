import SwiftUI
import UserNotifications

struct AlertSeries: View {
    @State private var title = ""
    @State private var first = Date().addingTimeInterval(3600)
    @State private var count = 3
    @State private var spacing = 1
    @State private var saved = [String:[UNNotificationRequest]]()
    @State private var status = ""
    @State private var busy = false
    private let center = UNUserNotificationCenter.current()
    private var dates: [Date] {
        (0..<count).compactMap { Calendar.current.date(byAdding:.day,value:$0 * spacing,to:first) }
    }
    var body: some View {
        CompassForm("AlertSeries",["Local alerts", "Review dates"]) {
            Section("Local alerts") {
                LifeFill(field:"alerts",target:$title)
                TextField("Reminder",text:$title).guideField("Reminder",empty:title.isEmpty)
                DatePicker("First",selection:$first,in:Date.now...)
                Stepper("Every \(spacing) day(s)",value:$spacing,in:1...30)
                Stepper("\(count) alerts",value:$count,in:2...14)
            }.id("Local alerts")
            Section("Review dates") {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(dates,id:\.self) { date in
                            VStack {
                                Text(date.formatted(.dateTime.weekday(.abbreviated)))
                                Text(date.formatted(.dateTime.day())).font(.title.bold())
                                Text(date.formatted(.dateTime.month(.abbreviated).year()))
                                Text(date,style:.time).font(.caption)
                            }.padding(10).compassCard().accessibilityElement(children:.combine)
                        }
                    }
                }
                Button("Schedule these dates") { Task { await schedule(dates,title) } }
                    .disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || dates.count != count)
                Text(status)
            }.id("Review dates")
            ForEach(saved.keys.sorted(),id:\.self) { key in
                let items = saved[key] ?? []
                Section(items.first?.content.body ?? "Series") {
                    ForEach(items,id:\.identifier) { item in
                        if let when = item.trigger?.nextSeriesDate { Text(when.formatted()) }
                    }
                    Button("Cancel future alerts",role:.destructive) {
                        center.removePendingNotificationRequests(withIdentifiers:items.map(\.identifier))
                        saved[key] = nil
                    }
                }
            }
        }.disabled(busy).pageIdentity("AlertSeries").navigationTitle("Alert series").task { await reload() }
    }
    private func reload() async {
        let requests = await center.pendingNotificationRequests()
        saved = Dictionary(grouping:requests.filter { $0.identifier.hasPrefix("series.") }
            .sorted { ($0.trigger?.nextSeriesDate ?? .distantFuture) < ($1.trigger?.nextSeriesDate ?? .distantFuture) },
            by:{ $0.content.threadIdentifier })
    }
    private func schedule(_ days:[Date],_ text:String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        var ids = [String]()
        do {
            guard try await center.requestAuthorization(options:[.alert,.sound]) else { status = "Allow notifications in Settings."; return }
            let pending = await center.pendingNotificationRequests()
            guard days.count + pending.count <= 64, days.allSatisfy({ $0 > Date.now.addingTimeInterval(2) }) else {
                status = "Check the first date and available notification slots."; return
            }
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = text
            content.sound = .default
            content.threadIdentifier = UUID().uuidString
            for day in days {
                let id = "series." + UUID().uuidString
                ids.append(id)
                let trigger = UNCalendarNotificationTrigger(dateMatching:Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second],from:day),repeats:false)
                try await center.add(UNNotificationRequest(identifier:id,content:content,trigger:trigger))
            }
            title = ""
            status = "Scheduled \(days.count) alerts."
        } catch {
            center.removePendingNotificationRequests(withIdentifiers:ids)
            status = error.localizedDescription
        }
        await reload()
    }
}

private extension UNNotificationTrigger {
    var nextSeriesDate: Date? { (self as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
}
