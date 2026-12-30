import Foundation

struct VerificationItem:Codable,Identifiable,Hashable {
    let id,title,kind,source,revision:String
    let route:Int?
    let dependencies:[String]
    var instruction:String {
        let test:String
        switch kind {
        case "Input","Form": test = "Enter a disposable value, try invalid input and dismiss the keyboard. Cancel the draft."
        case "Gesture": test = "Perform the gesture, then scroll past the control and return."
        case "Setting": test = "Record the current setting. Change a reversible, non-security preference, relaunch and restore it."
        case "Navigation","Workspace","Screen": test = "Open the destination, scroll, go back and reopen. Check that the previous draft survives."
        case "Voice": test = "Use a harmless local query, interrupt speech and retry. Check the route and transcript."
        case "Security": test = "Check denial, then grant only intended access. Verify protected content stays hidden when locked."
        case "Storage","Memory": test = "Save an isolated fixture, reopen after relaunch and compare fields. Remove only the fixture."
        case "Button","Control": test = "Activate in a disposable session. Inspect the next view or prompt and cancel."
        default: test = "Exercise this feature in a disposable session. Compare the result with the original input and repeat once."
        }
        return test+" Stop before external writes, disclosure, payments or destructive actions."
    }
    var expected:String {
        switch kind {
        case "Input","Form": return "Input is readable, invalid values are rejected and Cancel leaves stored records unchanged."
        case "Workspace","Screen","Navigation": return "Correct page, usable navigation, no lost edits or blocked gestures."
        case "Storage","Memory": return "Exactly one copy with matching fields remains after relaunch."
        case "Setting": return "The chosen value survives restart and restoration."
        case "Gesture": return "Only the intended element responds. Adjacent controls remain usable."
        default: return "The documented behavior of "+title+" is observable with no unauthorized changes."
        }
    }
}

enum SetupState:String,Codable,CaseIterable {
    case required = "Setup required", partial = "Partially configured", ready = "Set up", blocked = "Blocked", exempt = "Not applicable"
}
enum TestVerdict:String,Codable,CaseIterable {
    case untested = "Not tested", running = "Testing", pass = "Pass", fail = "Fail", blocked = "Blocked", retest = "Retest required", exempt = "Not applicable"
}
struct Inspection:Codable,Identifiable {
    var id = UUID()
    var time = Date()
    let build:String
    let status:TestVerdict
    let method:String
    var evidence = ""
    var comment = ""
}
struct VerificationChange:Codable {
    var build:String
    var added,modified,removed:[String]
    var previous:String
}
struct VerificationLedger:Codable {
    var schema = 1
    var build = ""
    var versions = [String:String]()
    var changes = [VerificationChange]()
    var setup = [String:SetupState]()
    var history = [String:[Inspection]]()
    var active:String?
    var selectedWorkspace:Int?
    var selectedVerdict:TestVerdict?
    var alphabetical:Bool?
    var lastProbe:[String:UUID]?
    var selection = "Essential"
    var search = ""
    var kind = ""
    var marker = UUID()
    mutating func install(_ items:[VerificationItem],build current:String) throws {
        guard schema == 1,!items.isEmpty,Set(items.map(\.id)).count == items.count else { throw CocoaError(.fileReadCorruptFile) }
        let next = Dictionary(uniqueKeysWithValues:items.map { ($0.id,$0.revision+"|"+$0.dependencies.sorted().joined(separator:"|")) })
        guard current != build || versions != next else { return }
        let added = Set(next.keys).subtracting(versions.keys)
        let removed = Set(versions.keys).subtracting(next.keys)
        var affected = Set(next.keys.filter { versions[$0] != next[$0] }).union(removed)
        var count = -1
        while count != affected.count {
            count = affected.count
            for item in items where !affected.isDisjoint(with:item.dependencies) { affected.insert(item.id) }
        }
        let change = VerificationChange(build:current,added:added.sorted(),modified:affected.subtracting(added).subtracting(removed).sorted(),removed:removed.sorted(),previous:build)
        changes.append(change)
        // Cross-feature effects of a binary update cannot be ruled out.
        if current == build {
            for key in affected where history[key]?.last?.status == .pass {
                record(key,.retest,method:"Changed dependency")
            }
        }
        build = current
        versions = next
        if let active,next[active] == nil { self.active = nil }
    }
    func verdict(_ key:String,now:Date = Date()) -> TestVerdict {
        guard let last = history[key]?.last else { return .untested }
        if last.status == .running { return .retest }
        if last.status == .pass && (last.build != build || now.timeIntervalSince(last.time) > 30*86400) { return .retest }
        return last.status
    }
    mutating func record(_ key:String,_ status:TestVerdict,method:String,evidence:String = "",comment:String = "",date:Date = Date()) {
        guard versions[key] != nil else { return }
        history[key,default:[]].append(Inspection(time:date,build:build,status:status,method:method,evidence:evidence,comment:String(comment.prefix(1500))))
    }
    func counts(_ ids:[String]) -> [TestVerdict:Int] {
        ids.reduce(into:[:]) { $0[verdict($1),default:0] += 1 }
    }
}

extension VerificationLedger {
    /// A local recovery point can supply missing evidence. It cannot replace
    /// newer findings, revive permission grants or reapply a service action.
    mutating func mergeSnapshot(_ snapshot:Self) throws -> Int {
        guard snapshot.schema == 1 else { throw CocoaError(.fileReadCorruptFile) }
        var count = 0
        for (key,events) in snapshot.history {
            let current = history[key] ?? []
            var ids = Set(current.map(\.id))
            let missing = events.filter { ids.insert($0.id).inserted }
            guard !missing.isEmpty else { continue }
            history[key] = missing+current
            count += missing.count
            if current.isEmpty,missing.last?.status == .pass {
                record(key,.retest,method:"Recovered evidence")
            }
        }
        for (key,value) in snapshot.setup where setup[key] == nil && versions[key] != nil {
            setup[key] = value == .ready ? .partial : value
        }
        return count
    }
}
