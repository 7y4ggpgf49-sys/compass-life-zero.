import Foundation

/// A one-way report projection. Never serialize the ledger, user-entered notes,
/// account names, search strings, session state or arbitrary diagnostic text.
struct VerificationReport: Encodable {
    struct Event: Encodable {
        let at: Date
        let build, method, result: String
        let observation: String?
        init(_ item: Inspection) {
            at = item.time
            build = VerificationReport.version(item.build)
            result = item.status.rawValue
            let methods = ["User","User • simulator","User • device observation","User voice","Local diagnostic","Setup changed","Changed dependency","Connection scope changed","Connection probe"]
            method = methods.contains(item.method) ? item.method : "Other"
            if item.evidence == "Thermal or memory pressure" ||
                item.evidence.range(of:#"^Response code -?[0-9]{3,4}$"#,options:.regularExpression) != nil {
                observation = item.evidence
            } else if item.evidence.range(of:#"^(iPhone|iPad|iPod touch) • [0-9.]{1,16} • thermal [0-3]$"#,options:.regularExpression) != nil {
                observation = item.evidence
            } else {
                observation = nil
            }
        }
    }
    struct Entry: Encodable {
        let feature: VerificationItem
        let setup, result: String
        let history: [Event]
        let group: String
        let change: String?
        let steps, expected: String?
        let retries:Int
        let deferred:Bool
    }
    struct Comparison: Encodable {
        let previous, current: String
        let added, modified, removed: Int
    }
    struct Probe: Encodable {
        let id:String
        let at:Date
        let build:String
        let automatic:Bool
        let confirmed:Bool
        let failed:Bool
        let code:Int?
        var outcome:String { confirmed ? "Verified response" : (failed ? "Check failed" : "Unverified") }
        var next:String {
            switch code {
            case 401,403: return "Review sign-in and grants before retesting."
            case 429: return "Wait for the service rate limit before a single retry."
            case 500,502,503,504: return "Review service availability and retry once after recovery."
            case -1009,-1005,-1001,-1003,-1004: return "Check network availability and retry after reconnecting."
            default: return confirmed ? "Only the tested response was verified." : "Review configuration before retesting."
            }
        }
    }
    struct Snapshot: Encodable {
        let crashAndHangReports: Int
        let completedTestReports: Int
        let thermalState: Int
        let availableMemoryMB: Int?
        let checkpointTime: Date?
    }

    let heading, build: String
    let repository = "7y4ggpgf49-sys/compass-life-zero."
    let generated: Date
    let comparisons: [Comparison]
    let metrics: [String]
    let notes: [String]
    let snapshot: Snapshot?
    let entries: [Entry]
    let checks: [Probe]

    static func version(_ value:String) -> String {
        guard !value.isEmpty else { return "No earlier build" }
        return value.range(of:#"^[0-9.?]{1,18}( \([0-9.?]{1,10}\))?$"#, options:.regularExpression) != nil ? value : "Unavailable"
    }
    private static func group(_ feature:VerificationItem) -> String {
        let key = (feature.kind+" "+feature.source+" "+feature.title).lowercased()
        func has(_ words:[String]) -> Bool { words.contains(where:key.contains) }
        if has(["storage","backup","restore","security","privacy","keychain","persistence","data loss"]) { return "1 • Data and security" }
        if has(["crash","stability","freeze","hang ","memory","conversation","relaunch"]) { return "2 • Stability and continuity" }
        if has(["connection","integration","authorization","permission","sync","watch"]) { return "4 • Integrations" }
        if has(["performance","animation","thermal","frame rate"]) { return "5 • Performance" }
        if has(["appearance","portrait","theme","color"]) { return "6 • Appearance" }
        return "3 • Core operations"
    }
    init(items:[VerificationItem],book:VerificationLedger,setup:[String:SetupState],directive:Bool,
         snapshot:Snapshot? = nil,probes:[Probe] = [],now:Date = Date()) throws {
        self.snapshot = snapshot
        generated = now
        build = Self.version(book.build)
        heading = directive ? "Compass • Codex repair directive" : "Compass • Verification report"
        comparisons = book.changes.map {
            Comparison(previous:Self.version($0.previous),current:Self.version($0.build),
                       added:$0.added.count,modified:$0.modified.count,removed:$0.removed.count)
        }
        let added = Set(book.changes.last?.added ?? [])
        let modified = Set(book.changes.last?.modified ?? [])
        let baseline = book.changes.last?.previous.isEmpty == true
        var stats = [TestVerdict:Int]()
        var required = 0, ready = 0
        var result = [Entry]()
        for item in items {
            try Task.checkCancellation()
            let verdict = book.verdict(item.id,now:now)
            if directive && verdict != .fail && verdict != .blocked { continue }
            stats[verdict,default:0] += 1
            let config = setup[item.id] ?? book.setup[item.id] ?? .exempt
            if config != .exempt { required += 1 }
            if config == .ready { ready += 1 }
            let issue = verdict == .fail || verdict == .blocked
            let history = (book.history[item.id] ?? []).map { Event($0) }
            let group = directive ? Self.group(item) : item.kind
            let change:String? = modified.contains(item.id) ? "Affected" : (added.contains(item.id) && !baseline ? "New" : nil)
            result.append(Entry(feature:item,setup:config.rawValue,result:verdict.rawValue,history:history,
                                group:group,change:change,steps:issue ? item.instruction : nil,expected:issue ? item.expected : nil,
                                retries:book.guidance?.attempts[item.id] ?? 0,deferred:book.guidance?.deferred.contains(item.id) == true))
        }
        entries = result.sorted { lhs,rhs in
            if lhs.group != rhs.group { return lhs.group < rhs.group }
            if lhs.feature.source != rhs.feature.source { return lhs.feature.source < rhs.feature.source }
            return lhs.feature.id < rhs.feature.id
        }
        let scope = Set(entries.compactMap { entry -> String? in
            guard entry.feature.id.hasPrefix("connection.") else { return nil }
            return entry.feature.id.split(separator:".").prefix(2).joined(separator:".")
        })
        checks = probes.filter { scope.contains($0.id) }
        let passed = stats[.pass,default:0]
        let tested = passed + stats[.fail,default:0]
        func metric(_ name:String,_ value:Int,_ total:Int) -> String {
            name+" • "+(total == 0 ? "No applicable results" : "\(value) / \(total)")
        }
        metrics = ["Selected entries • \(result.count)",metric("Setup",ready,required),
                   metric("Verification coverage",tested,result.count-stats[.exempt,default:0]),
                   metric("Pass rate among tested",passed,tested)] +
            TestVerdict.allCases.map { $0.rawValue+" • "+String(stats[$0,default:0]) }
        var info = [
            "Counts apply only to this selection. Build comparisons cover the registry.",
            "Source sites include internal implementation checks. A route opening does not verify every control.",
            "Free text, personal records and raw logs are excluded. Automated checks and user reports are separate evidence."
        ]
        if directive {
            info.append(result.isEmpty ? "No unresolved failures or blockers in the selection." :
                "Investigate failures by priority, grouping shared dependencies. Reproduce in isolation and preserve original records. A blocked test needs its prerequisite checked first.")
            info.append("Use the cited implementation sites as starting points. No root cause is confirmed by these verdicts. Verify each hypothesis before changing code.")
            info.append("Add regression tests for each failure and affected dependency. Rerun with denial and recovery paths. Accept only verified outcomes with no data loss or unauthorized actions.")
        } else {
            info.append("Review failures and blocked prerequisites first. Retest changed features on the current build.")
        }
        notes = info
    }
    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        return try encoder.encode(self)
    }
    func text() throws -> String {
        let date = ISO8601DateFormatter()
        var lines = [heading,repository,"Build "+build+" • "+date.string(from:generated),""] + metrics + [""] + notes
        if let s = snapshot {
            lines += ["","Device evidence","Crash and hang reports • \(s.crashAndHangReports)",
                      "Saved test reports • \(s.completedTestReports)","Current thermal state • \(s.thermalState)"]
            if let mb = s.availableMemoryMB,let time = s.checkpointTime {
                lines.append("Available memory • \(mb) MB at "+date.string(from:time))
            }
        }
        for item in comparisons {
            lines.append("\(item.previous) → \(item.current) • \(item.added) new, \(item.modified) affected, \(item.removed) removed")
        }
        if !checks.isEmpty {
            lines += ["","Connection probes • independent of workflow verdicts"]
            for check in checks {
                let method = check.automatic ? "Automatic" : "Manual request"
                let code = check.code.map { " • code "+String($0) } ?? ""
                lines.append(check.id+" • "+date.string(from:check.at)+" • "+check.build)
                lines.append(method+" • "+check.outcome+code+" • "+check.next)
            }
        }
        var group = ""
        for entry in entries {
            try Task.checkCancellation()
            let item = entry.feature
            if entry.group != group {
                group = entry.group
                lines += ["",group]
            }
            lines += ["",item.title+" • "+entry.result+" • "+entry.setup,
                      item.id+" • "+item.source]
            if let route = item.route { lines.append("Destination • workspace "+String(route)) }
            if entry.deferred { lines.append("Deferred in current session") }
            if entry.retries > 0 { lines.append("Guided reopen requests • "+String(entry.retries)) }
            if let change = entry.change { lines.append("Build impact • "+change) }
            if !item.dependencies.isEmpty { lines.append("Depends on "+item.dependencies.joined(separator:", ")) }
            if let steps = entry.steps, let expected = entry.expected {
                lines += ["Reproduce • "+steps,"Expected • "+expected,"Recorded outcome • "+entry.result]
            }
            for event in entry.history {
                lines.append(date.string(from:event.at)+" • "+event.build+" • "+event.method+" • "+event.result)
                if let value = event.observation { lines.append(value) }
            }
        }
        return lines.joined(separator:"\n")
    }
}
