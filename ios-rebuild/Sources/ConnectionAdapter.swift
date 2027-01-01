import Foundation

/// Capability descriptions are distinct from runtime evidence and grant no authority.
enum ConnectionAdapter:String,CaseIterable,Identifiable,Codable {
    case server, catalog, generation, backup, gmail, googleCalendar, bank, credit, cloud, vault
    case calendar, reminders, health, watch, contacts, notes, files, shortcuts, notifications, location
    case googleTasks, microsoft

    var id:String { "connection."+rawValue }
    var probe:AccessProbe? {
        switch self {
        case .server:return .server
        case .catalog:return .ai
        case .generation:return .generation
        case .backup:return .backup
        case .gmail:return .gmail
        case .googleCalendar:return .calendar
        case .bank:return .bank
        case .credit:return .credit
        default:return nil
        }
    }

    var title:String { probe?.rawValue ?? profile.0 }
    var requirement:String { profile.1 }
    var capabilities:String { profile.2 }
    var test:String { profile.3 }
    var coverage:String {
        switch self {
        case .microsoft,.googleTasks:return "Additional development required"
        case .notes:return "No direct library access"
        case .credit:return "Manual tracking"
        case .health,.watch:
            #if PERSONAL_BUILD
            return "Direct access requires provisioned build"
            #else
            return "Requires Apple provisioning"
            #endif
        case .server,.catalog,.generation,.backup,.gmail,.googleCalendar,.bank,.cloud,.vault:
            return "Requires service configuration"
        default:return "Partial support"
        }
    }
    private var profile:(String,String,String,String) {
        switch self {
        case .server:return ("","HTTPS origin and owner Keychain token","Authenticated status read","Check the private server and confirm a valid response after relaunch.")
        case .catalog:return ("","Groq on private server","Read available model identifiers","Check model discovery and confirm the selected model is listed.")
        case .generation:return ("","Configured primary provider and explicit quota approval","Send a test question without personal context","Enable the short AI check and require the expected answer.")
        case .backup:return ("","Free OpenRouter provider enabled with consent","Separate test question without history","Enable only the free backup check and verify its reply.")
        case .gmail:return ("","Server OAuth grant for Gmail","Read mail and draft replies. Sending needs separate approval.","Run the Gmail read check. Verify grant again after restart. Do not send mail.")
        case .googleCalendar:return ("","Calendar ID and Google consent on the private server","Calendar reads and approved changes through Google tools","Check read access, then compare one authorized event with its source.")
        case .bank:return ("","Authorized Plaid link and production eligibility. Provider fees possible.","Read balances by request and review transaction imports. CSV remains available.","Review connection status. A saved link alone does not verify account access.")
        case .credit:return ("","Manual entry or a separate authorized credit feed","Record credit readings manually","Review existing entries without requesting a credit pull.")
        case .cloud:return ("Compass Cloud","Sign in and select session retention","Manage the cloud account session","Check sign-in after relaunch and confirm the expected account.")
        case .vault:return ("Encrypted synchronization","Private server, recovery key and selected data groups","Two-way revision sync with conflict review, pending retry and optional background refresh","Use disposable records on isolated accounts. Confirm revisions, offline retry, conflicts and restart.")
        case .calendar:return ("Apple Calendar","EventKit full access to read calendars","Read events and review calendar edits","Check permission and compare a known event after editing it in Calendar.")
        case .reminders:return ("Apple Reminders","EventKit Reminders authorization","Review reminders and add items to the selected system list","Confirm permission and compare one existing due reminder after restart.")
        case .health:return ("Apple Health","HealthKit entitlement and category grants, or a user-selected export","Read selected categories where available or import an export","Compare a known sample with the source. Absence does not establish denial.")
        case .watch:return ("Apple Watch","Paired device. Companion needs its own provisioning.","System notification mirroring and provisioned companion exchange","Confirm pairing and installation separately from reachability. Inspect a notification on the Watch.")
        case .contacts:return ("Contacts","Select one contact through the system picker","Use selected details for a draft","Check the selected detail then cancel without sending.")
        case .notes:return ("Apple Notes","Share or export a supported document manually","Import selected files into Studio","Export an isolated note to Files and inspect its contents in Studio.")
        case .files:return ("Files and iCloud Drive","System document picker with selected file access","Import and export files. No automatic iCloud database mirror.","Open an isolated file and compare an exported copy.")
        case .shortcuts:return ("Shortcuts and Siri","Enable the desired shortcut","Launch registered intents","Run a read-only shortcut and verify the destination.")
        case .notifications:return ("Notifications","iOS alerts permission and desired presentation settings","Local scheduling and action routing","Check system authorization. Separately confirm delivery, sound, action routing and Watch presentation.")
        case .location:return ("Location reminders","Location and notification permissions","Monitor selected reminder regions","Confirm permission and test region entry while stationary before travelling.")
        case .googleTasks:return ("Google Tasks","Additional OAuth scope and adapter required","No native Tasks synchronization","Do not infer access from Google Calendar. Recheck after a supported build.")
        case .microsoft:return ("Microsoft Graph","Microsoft OAuth application and adapter required","No direct Outlook, Calendar or To Do sync","Review Apple Calendar for accounts configured in iOS. Graph requires separate authorization.")
        }
    }
}

struct ConnectionEvidence:Codable,Identifiable {
    let id:UUID
    let adapter:ConnectionAdapter
    let when:Date
    let build:String
    let passed:Bool
    let failed:Bool
    let summary:String
    let automatic:Bool
    let retryable:Bool
    let status:Int?
    init(_ adapter:ConnectionAdapter,_ result:AccessProbe.Outcome,build:String,detail:String,automatic:Bool,status:Int?,when:Date = Date()) {
        id = UUID()
        self.adapter = adapter
        self.when = when
        self.build = build
        if case .verified = result { passed = true } else { passed = false }
        failed = result.failed
        self.automatic = automatic
        self.status = status
        summary = [result.description,detail].filter{!$0.isEmpty}.joined(separator:" · ")
        retryable = failed && [408,429,500,502,503,504,-1001,-1003,-1004,-1005,-1009].contains(status ?? 0)
    }
}

/// Evidence partitioned by an opaque local account binding. No raw API messages.
struct ConnectionLedger:Codable {
    var schema = 1
    var automatic = false
    var includeCatalog = false
    var records = [ConnectionEvidence]()
    var successes = [String:Date]()
    var retryCount = 0
    var nextAttempt:Date?
    var needsReview = false
    mutating func append(_ record:ConnectionEvidence) {
        records.append(record)
        if records.count > 150 {
            // Keep the newest result per service even during repeated outages.
            var seen = Set<ConnectionAdapter>()
            var keep = Set<UUID>()
            for item in records.reversed() where seen.insert(item.adapter).inserted { keep.insert(item.id) }
            for item in records.reversed() where keep.count < 150 { keep.insert(item.id) }
            records.removeAll { !keep.contains($0.id) }
        }
        if record.passed { successes[record.adapter.id] = record.when }
        guard record.adapter == .server else { return }
        if record.passed {
            retryCount = 0
            needsReview = false
            nextAttempt = record.when.addingTimeInterval(6*3600)
        } else if record.retryable && retryCount < 3 {
            let delay = max(record.status == 429 ? 900.0 : 0.0,[60.0,300,1200][max(0,retryCount)])
            nextAttempt = record.when.addingTimeInterval(delay)
            retryCount += 1
        } else {
            needsReview = true
            nextAttempt = nil
        }
    }
    func due(now:Date,active:Bool,available:Bool,conserving:Bool) -> Bool {
        automatic && active && available && !conserving && !needsReview && now >= (nextAttempt ?? .distantPast)
    }
    func latest(_ adapter:ConnectionAdapter) -> ConnectionEvidence? {
        records.last { $0.adapter == adapter }
    }
}
