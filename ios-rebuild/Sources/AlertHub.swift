import SwiftUI
import UserNotifications
import CoreLocation

@MainActor final class AlertHub: ObservableObject {
    static let shared = AlertHub()
    static let prefix = "compass.alert."
    private let center = UNUserNotificationCenter.current()
    private let file = URL.applicationSupportDirectory.appending(path:"FocusAlerts-v1.json")
    @Published private(set) var archive = AlertArchive()
    @Published private(set) var permission:UNAuthorizationStatus = .notDetermined
    @Published private(set) var lockScreen = false
    @Published private(set) var soundsAvailable = false
    @Published private(set) var upcoming:[AlertPlan] = []
    @Published private(set) var deferred = false
    @Published var message = ""
    @Published var destination:Int?
    @Published var openDashboard = false
    private var busy = false
    private var again = false
    private var readable = false
    var unread:Int { archive.history.filter { !$0.read }.count }
    var allowed:Bool { AlertPolicy.authorized(permission.rawValue) }
    var background:Bool {
        !archive.reminders.isEmpty || !archive.prefs.enabled.isDisjoint(with:[.morning,.evening,.task,.overdue,.bill,.calendar,.finance])
    }
    private init() { load() }
    private func load() {
        do {
            archive = try DeviceEnvelope.load(AlertArchive.self,from:file,legacy:true) ?? AlertArchive()
            readable = true
        } catch { message = "Unlock iPhone to reload alerts. Unreadable data will be preserved." }
    }
    func save() throws {
        guard readable else { throw VaultProblem("Alert storage is unavailable. Unlock and refresh.") }
        try DeviceEnvelope.save(archive,to:file)
    }
    func persist() {
        do { try save() } catch { message = error.localizedDescription }
    }
    func feedback() {
        if archive.prefs.haptics && UIApplication.shared.applicationState == .active {
            UIImpactFeedbackGenerator(style:.light).impactOccurred()
        }
    }
    func isEnabled(_ kind:AlertKind) -> Bool { archive.prefs.enabled.contains(kind) }
    func setEnabled(_ kind:AlertKind,_ value:Bool) async {
        if value { archive.prefs.enabled.insert(kind) }
        else {
            archive.prefs.enabled.remove(kind)
            if kind == .location { for index in archive.places.indices { archive.places[index].registered = false } }
        }
        persist()
        await refresh()
    }
    func applyInterviewSound(_ enabled:Bool,sound:Bool) throws {
        let previous = archive.prefs
        if sound { archive.prefs.sound = enabled } else { archive.prefs.haptics = enabled }
        do { try save() } catch { archive.prefs = previous; throw error }
        Task { await refresh() }
    }
    func update(_ preferences:AlertPreferences) {
        if archive.prefs.badge && !preferences.badge { Task { try? await center.setBadgeCount(0) } }
        archive.prefs = preferences
        persist()
        Task { await refresh() }
    }
    func request() async {
        do { _ = try await center.requestAuthorization(options:[.alert,.sound,.badge]) }
        catch { message = error.localizedDescription }
        await refresh()
    }
    func remind(title:String,date:Date,repeatRule:AlertRepeat,topic:ReminderTopic = .general) async throws {
        let clean = title.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty,clean.count <= 180, date.timeIntervalSinceNow >= 2 else { throw VaultProblem("Enter up to 180 characters and choose a future time.") }
        guard isEnabled(.reminder) else { throw VaultProblem("Turn on reminders in Focus and alerts.") }
        if !allowed { await request() }
        guard allowed else { throw VaultProblem("Allow notifications in iPhone Settings first.") }
        guard archive.reminders.count < 200 else { throw VaultProblem("Remove an old reminder first.") }
        let row = AlertPlan(id:UUID().uuidString,title:clean,date:date,kind:.reminder,repeatRule:repeatRule,topic:topic == .general ? nil : topic.rawValue)
        guard !archive.reminders.contains(where:{$0.duplicates(row)}) else {
            throw VaultProblem("That reminder is already saved. Review scheduled reminders or retry notification delivery.")
        }
        archive.reminders.append(row)
        do { try save() } catch { archive.reminders.removeAll { $0.id == row.id }; throw error }
        await refresh()
        guard upcoming.contains(where:{ $0.original == row.id }) else {
            throw VaultProblem("Saved for retry. Check notification capacity and access in Focus and alerts.")
        }
        feedback()
    }
    func test() async {
        if !allowed { await request() }
        guard allowed else { message = "Allow notifications in Settings."; return }
        archive.reminders.removeAll { $0.kind == .test }
        archive.reminders.append(AlertPlan(id:"test."+UUID().uuidString,title:"Your Compass alerts are working.",date:Date.now.addingTimeInterval(10),kind:.test))
        persist()
        await refresh()
        if let row = upcoming.first(where:{ $0.kind == .test }) { message = "Test scheduled for " + row.date.formatted(date:.omitted,time:.standard) }
    }
    func cancel(_ id:String) async {
        archive.reminders.removeAll { $0.id == id || $0.original == id }
        archive.places.removeAll { $0.id == id }
        persist()
        await refresh()
    }
    func mark(_ id:String? = nil) {
        for i in archive.history.indices where id == nil || archive.history[i].id == id { archive.history[i].read = true }
        persist()
        Task { await badge() }
    }
    func clearHistory() async {
        let delivered = await center.deliveredNotifications()
        center.removeDeliveredNotifications(withIdentifiers:delivered.map(\.request.identifier).filter { $0.hasPrefix(Self.prefix) })
        archive.history = []
        persist()
        await badge()
    }
    func resolve(_ id:String,approve:Bool) async {
        do {
            if approve { try AlertSources.complete(id) }
            message = approve ? "Task completed." : "Task unchanged."
        } catch { message = error.localizedDescription }
        archive.approvals.removeAll { $0 == id }
        for i in archive.history.indices where archive.history[i].plan.original == id { archive.history[i].action = message }
        persist()
        await refresh()
    }
    func add(_ region:AlertRegion) async throws {
        guard isEnabled(.location), archive.places.count < 20 else { throw VaultProblem("Enable location alerts and keep fewer than 20 regions.") }
        archive.places.append(region)
        do { try save() } catch { archive.places.removeAll { $0.id == region.id }; throw error }
        await refresh()
        guard archive.places.contains(where:{ $0.id == region.id && $0.registered }) else { throw VaultProblem("Saved for retry. Check notification slots and location permissions.") }
    }
    private func badge() async {
        if archive.prefs.badge { try? await center.setBadgeCount(unread) }
    }
    func refresh() async {
        if busy {
            again = true
            while busy && !Task.isCancelled { try? await Task.sleep(for:.milliseconds(50)) }
            return
        }
        busy = true
        defer { busy = false }
        repeat {
            again = false
            await reconcile()
        } while again && !Task.isCancelled
    }
    private func reconcile() async {
        if !readable { load() }
        guard readable else { return }
        let settings = await center.notificationSettings()
        permission = settings.authorizationStatus
        lockScreen = settings.lockScreenSetting == .enabled
        soundsAvailable = settings.soundSetting == .enabled
        await FocusClock.shared.recover()
        for item in await center.deliveredNotifications() {
            if let plan = decode(item) { archive.record(plan,delivered:item.date) }
        }
        await badge()
        let pending = await center.pendingNotificationRequests()
        let owned = pending.filter { $0.identifier.hasPrefix(Self.prefix) }
        let existing = Dictionary(owned.map { ($0.identifier,$0) },uniquingKeysWith:{ _,new in new })
        let now = Date()
        let prefs = archive.prefs
        archive.reminders.removeAll { $0.repeatRule == .once && AlertPolicy.adjusted($0.date,prefs) <= now }
        if allowed && isEnabled(.location) {
            archive.places.removeAll { !$0.recurring && $0.registered && existing[Self.prefix+$0.id] == nil }
        }
        guard allowed else {
            archive.scheduled = []
            upcoming = []
            for i in archive.places.indices { archive.places[i].registered = false }
            center.removePendingNotificationRequests(withIdentifiers:Array(existing.keys))
            persist()
            return
        }
        var entries = archive.reminders + FocusClock.shared.requests(now:now)
        do { entries += try await AlertSources.plans(now:now) }
        catch { message = "Planner refresh failed. " + error.localizedDescription; persist(); return }
        guard !Task.isCancelled else { return }
        let capacity = max(0,64-pending.count+owned.count)
        let regions = isEnabled(.location) ? Array(archive.places.prefix(capacity)) : []
        let slots = capacity - regions.count
        let merged = AlertPolicy.reconcileSources(entries,archive:archive,now:now)
        let plans = AlertPolicy.plans(merged,archive:archive,now:now,capacity:slots+1,nativeRepeats:true)
        let wanted = Array(plans.prefix(slots))
        deferred = plans.count > slots || (isEnabled(.location) && archive.places.count > regions.count)
        let targets = Set((wanted.map(\.id)+regions.map(\.id)).map { Self.prefix + $0 })
        center.removePendingNotificationRequests(withIdentifiers:existing.keys.filter { !targets.contains($0) })
        var accepted:[AlertPlan] = []
        for plan in wanted {
            let trigger:UNNotificationTrigger
            if let match = AlertPolicy.systemRepeat(plan,now:now) {
                trigger = UNCalendarNotificationTrigger(dateMatching:match,repeats:true)
            } else {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,plan.date.timeIntervalSinceNow),repeats:false)
            }
            if await install(plan,trigger:trigger,prior:existing[Self.prefix+plan.id]) { accepted.append(plan) }
        }
        for row in regions {
            let region = CLCircularRegion(center:CLLocationCoordinate2D(latitude:row.latitude,longitude:row.longitude),radius:row.radius,identifier:row.id)
            region.notifyOnEntry = row.arrival
            region.notifyOnExit = !row.arrival
            let trigger = UNLocationNotificationTrigger(region:region,repeats:row.recurring)
            let plan = AlertPlan(id:row.id,title:row.title,date:.distantFuture,kind:.location,original:row.id)
            if await install(plan,trigger:trigger,prior:existing[Self.prefix+row.id]),
               let i = archive.places.firstIndex(where:{ $0.id == row.id }) { archive.places[i].registered = true }
        }
        archive.scheduled = accepted
        upcoming = accepted
        persist()
    }
    private func install(_ plan:AlertPlan,trigger:UNNotificationTrigger,prior:UNNotificationRequest?) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = "Compass · " + plan.kind.label
        content.body = archive.prefs.previews || plan.kind == .test ? plan.title : "Open Compass for details."
        content.threadIdentifier = plan.kind.rawValue
        content.categoryIdentifier = Self.category(plan.kind)
        if archive.prefs.sound && !(plan.kind == .location && archive.prefs.quiet) { content.sound = .default }
        let time = Int(plan.date.timeIntervalSince1970)
        let original = plan.original ?? plan.id
        content.userInfo = ["origin":original,"scheduled":time]
        if let topic = plan.topic { content.userInfo["topic"] = topic }
        if let old = prior?.content,old.userInfo["topic"] as? String == plan.topic, prior?.trigger?.repeats == trigger.repeats, old.body == content.body, (old.sound == nil) == (content.sound == nil),
           old.userInfo["scheduled"] as? Int == time,old.userInfo["origin"] as? String == original { return true }
        do {
            try await center.add(UNNotificationRequest(identifier:Self.prefix+plan.id,content:content,trigger:trigger))
            return true
        } catch { message = "Scheduling failed. " + error.localizedDescription; return false }
    }
    private func decode(_ notification:UNNotification) -> AlertPlan? {
        let request = notification.request, content = request.content
        guard request.identifier.hasPrefix(Self.prefix), let kind = AlertKind(rawValue:content.threadIdentifier),
              let origin = content.userInfo["origin"] as? String else { return nil }
        let key = String(request.identifier.dropFirst(Self.prefix.count))
        let saved = archive.scheduled.first { $0.id == key }?.title
        let custom = archive.reminders.first { $0.id == origin }?.title
        let place = archive.places.first { $0.id == origin }?.title
        let title = saved ?? custom ?? place ?? content.body
        return AlertPlan(id:key,title:title,date:notification.date,kind:kind,original:origin,topic:content.userInfo["topic"] as? String)
    }
    static func category(_ kind:AlertKind) -> String { "compass.local." + kind.rawValue }
    static func register() {
        let snooze = UNNotificationAction(identifier:"cz.snooze",title:"Snooze",options:[.authenticationRequired])
        let complete = UNNotificationAction(identifier:"cz.complete",title:"Complete",options:[.foreground,.authenticationRequired])
        let dismiss = UNNotificationAction(identifier:"cz.dismiss",title:"Dismiss",options:[])
        let categories = AlertKind.allCases.map { kind in
            let actions = [AlertKind.task,.overdue,.reminder].contains(kind) ? [complete,snooze,dismiss] : [snooze,dismiss]
            return UNNotificationCategory(identifier:category(kind),actions:actions,intentIdentifiers:[],options:[.customDismissAction])
        }
        UNUserNotificationCenter.current().setNotificationCategories(Set(categories))
    }
    func receive(_ notification:UNNotification,action:String) async {
        if !readable { load() }
        guard readable,let plan = decode(notification) else { return }
        let origin = plan.original ?? plan.id
        var result = ""
        switch action {
        case "cz.snooze":
            guard isEnabled(plan.kind) else { return }
            let when = Date().addingTimeInterval(Double(archive.prefs.snooze)*60)
            archive.reminders.append(AlertPlan(id:"later."+UUID().uuidString,title:plan.title,date:when,kind:plan.kind,original:origin,topic:plan.topic))
            result = "Snoozed"
        case "cz.complete":
            if plan.kind == .task || plan.kind == .overdue {
                if !archive.approvals.contains(origin) { archive.approvals.append(origin) }
                result = "Review completion"
            } else {
                archive.reminders.removeAll { ($0.id == origin && $0.repeatRule == .once) || $0.original == origin }
                result = "Completed"
            }
            destination = nil
            openDashboard = true
        case UNNotificationDefaultActionIdentifier:
            Stability.shared.mark(.notification)
            result = "Opened"
            destination = plan.destination
            openDashboard = true
        case "cz.dismiss",UNNotificationDismissActionIdentifier: result = "Dismissed"
        default: feedback()
        }
        archive.record(plan,delivered:notification.date,action:result)
        persist()
        if !action.isEmpty { await refresh() } else { await badge() }
    }
}
