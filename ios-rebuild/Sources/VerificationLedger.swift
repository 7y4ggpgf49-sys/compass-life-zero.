import Foundation

struct VerificationItem:Codable,Identifiable,Hashable {
    let id,title,kind,source,revision:String
    let route:Int?
    let dependencies:[String]
    var scene:String? = nil
    var fieldLine:Int? = nil
    func matchesField(file:String,line:Int) -> Bool {
        guard kind == "Input",fieldLine == line,let filename = file.split(separator:"/").last else { return false }
        return source.hasPrefix("Sources/"+String(filename)+":")
    }
    var instruction:String {
        if let detail = GuidedChecks.details(id) { return detail.0+" Use test data only. Stop before external writes or disclosure." }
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
        if let detail = GuidedChecks.details(id) { return detail.1 }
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
    var guidance:GuideSession?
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
/// Human observations. Registration alone never records an outcome.
enum GuidedChecks {
    static let rows:[(String,String,String,String,String)] = [
        ("transfer","Purposeful energy travel","FridayFlight.FridayFlight","After startup leave Friday untouched for a minute. Start guidance, open a field and switch workspaces. Repeat with movement locked.","No wandering. Transfers compress before moving, avoid controls and restore at rest. Locked position remains stable except for safety."),
        ("placement","Workspace clearance","FridayOrbit.FridaySurface","Switch tabs, open and dismiss the keyboard, then rotate the phone. Repeat with Reduce Motion.","No idle overlay or clipped edges. Touch and keyboard controls remain available."),
        ("standby","Standby and voice response","FridayDisplay.PresenceScene","Compare active speech with silence, interruption, sleep and Low Power Mode. Check both light and dark mode.","The energy display follows measured speech, stops reacting on interruption and leaves navigation responsive."),
        ("gait","Character movement acceptance","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Record walking, turns, seated rest, standing, weight shifts, pointing, landing and takeoff.","Inspect planted feet, hands, eyes and clothing. Energy motion does not verify skeletal animation."),
        ("briefing","Present a saved record","GravityPreview.ProjectionBriefing","Open fullscreen presence. In Present choose a logged metric, inspect a bar, then compare Missions with Mission Control. Use a test profile.","The selected date matches the local record. Missing days stay unknown. Friday follows the visible panel and does not cover its controls."),
        ("asset","Character load and energy recovery","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Open the full stage after a cold launch. Hide and restore Friday, then try the minimal mode.","A clothed continuous figure loads without blocking navigation. Minimal mode keeps Reply accessible."),
        ("hair","Hair and fitted clothing","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Inspect the hairline and cuffs in portrait and body views. Turn and reposition Friday.","Hair follows the head, hands stay attached, and clothing does not intersect skin."),
        ("light","Light and shadow","CinemaStudio.CinemaStudio","Blocked until an approved rig is enabled. Compare studio, synthetic, hologram and glass in both appearances.","Eyes and facial features remain readable with no flashing or overexposure."),
        ("guide","Attention and keyboard","WorkspaceJourney.FieldPresence","Open a guided field. Scroll, edit, rotate and dismiss the keyboard.","The highlighted field remains interactive. Friday stays clear of the target."),
        ("arrival","Arrival after interruption","FridayLivingLayer.FridayLivingLayer","Resume offline after switching away during a conversation. Check quiet hours.","History remains available locally and a repeated greeting does not interrupt typing."),
        ("battery","Low Power and thermal adaptation","FridayDisplay.PresenceScene","Record charge and thermal state, activate Low Power Mode and repeat a normal foreground session.","Reduced effects retain voice and keyboard access. Stop at a thermal warning."),
        ("face","Eyes and expression","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Inspect the portrait at rest and while listening. Watch the eyes, brows, lids and breathing.","No clipping, oscillation or discontinuous changes in identity."),
        ("speech","Playback and interruption","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Read a harmless reply aloud, pause and interrupt it. Repeat with headphones.","Mouth movement follows audible output and stops on interruption. Record any delay."),
        ("body","Body and hand joints","FridayDisplay.PresenceRig","Blocked until an approved rig is enabled. Switch to full body. Drag Friday across the screen and release.","Limbs remain attached and movement resumes without jumps."),
        ("material","Materials and particles","CinemaStudio.CinemaStudio","Select Golden Hologram, Obsidian Synthetic and Pure Energy. Restore the previous look.","Each selection changes the preview without losing conversation state."),
        ("travel","Navigation and placement","FridayLivingLayer.FridayLivingLayer","Start a draft. Reposition Friday, open Reply, rotate and switch workspace, then return.","Targets remain accessible above the keyboard and the draft survives."),
        ("dialogue","Long replies and selection","FridayBubble.FridayBubble","Compare Glass, Holographic and Subtitles with a long nonprivate reply. Scroll, expand, select, copy and collapse.","The reply stays readable and surrounding controls still respond."),
        ("reply","Reply continuity","FridayLivingLayer.FridayLivingLayer","Send a disposable local question. Dismiss the keyboard, relaunch, then inspect history.","One saved exchange is visible with the same roles and text."),
        ("look","Preset persistence","CinemaStudio.CinemaStudio","Save a named copy, relaunch, restore it, and undo.","Only cosmetic preferences change. The original appearance can be recovered."),
        ("motion","Reduced motion and VoiceOver","FridayPortrait.FridayPortrait","Enable Reduce Motion and navigate with VoiceOver. Test the minimal appearance.","Animation respects device preferences. Voice and text controls remain accessible."),
        ("power","Frame pacing and energy","FridayDisplay.PresenceRig","Compare Automatic and Battery Saver on the same page. Record measured frame rate, temperature state, memory and battery where available.","Rendering scales back under load. Record missing measurements as unavailable."),
        ("resume","Renderer lifecycle","FridayDisplay.PresenceScene","Background the app during a conversation. Resume, hide Friday, then restore.","No duplicate renderer, lost reply or microphone activation without permission."),
        ("agent","Agent appearance","MissionRooms.CrewAvatar","Open two distinct agent profiles, then read a disposable local note aloud.","The active profile uses its own tint and reacts only to that playback."),
        ("scope","Delegation and review","MissionPolicy.CrewBook","On an isolated install, reassign a pending step. Try to run it before approval.","The new assignment requires review. Completed findings stay unchanged."),
        ("halt","Emergency stop recovery","MissionEngine.MissionEngine","On an isolated install, stop a queued mission. Relaunch and inspect its status.","No new local mission runs until enabled again and reviewed."),
        ("conflict","Divergent readbacks","MissionPolicy.CrewBook","In a test account select two readers of the same source. Change the fixture between reads.","Disagreement blocks unattended completion. Inspect both findings before approving."),
        ("inheritance","Copied specialist restrictions","MissionPolicy.CrewBook","Copy a local specialist twice in Agent Studio. Enable the copies and approve a future disposable local read on the second copy. Suspend the original, relaunch and try to resume.","No read occurs. The job needs a new review and stays ineligible while any source is suspended."),
        ("prerequisite","Cancelled prerequisite","MissionPolicy.CrewBook","Create two disposable missions. Queue the second after the first. Cancel the first and relaunch.","The dependent job is blocked with the reason visible. No read or repeated retry occurs."),
        ("interruptedReply","Interrupt after reply","FridayLivingLayer.FridayLivingLayer","With history enabled ask a local test question, interrupt speech once the full answer is displayed, then relaunch offline.","Exactly one completed exchange remains available. No interrupted speech starts again."),
        ("inactiveEnergy","Energy after backgrounding","FridayDisplay.PresenceScene","Hide and restore the energy display. Lock the test phone during a transfer, unlock it and open Reply. Repeat under Reduce Motion.","A single energy display returns without the rejected character or a jump through a control. The conversation survives."),
        ("checkpoint","Mission checkpoint","MissionPolicy.CrewBook","Pause a multi-step fixture after its first read. Relaunch and resume the remaining work.","Each step has exactly one accepted finding and the original timeline remains available.")
    ]
    static let items:[VerificationItem] = rows.map { key,title,source,step,outcome in
        let mission = source.hasPrefix("Mission")
        return VerificationItem(id:"guided."+key,title:title,kind:mission ? "Mission scenario" : "Character observation",source:String(source.prefix(while:{$0 != "."}))+".swift",revision:step+outcome,route:mission ? 10 : nil,dependencies:["type:Sources/"+source])
    }
    static func details(_ id:String) -> (String,String)? {
        guard id.hasPrefix("guided."),let row = rows.first(where:{"guided."+$0.0 == id}) else { return nil }
        let gated = ["asset","hair","face","body","light","speech"].contains(row.0)
        let notice = gated ? "Character review blocked while the energy fallback is active. " : ""
        return (notice+row.3,row.4)
    }
}

enum GuideMode:String,Codable,CaseIterable {
    case all = "Complete everything", interview = "Personal interview", setup = "Missing setup"
    case tests = "Test everything", failures = "Repair failures", services = "Connect services"
    case changes = "New and changed", workspace = "One workspace", quick = "Quick session"
    case critical = "Critical only", custom = "Custom session", sequential = "Sequential", automatic = "Automatic checks"
}
enum GuideIntent:Equatable {
    case begin(GuideMode), resume, previous, skip, pause, retry
    static func parse(_ input:String) -> Self? {
        let key = input.lowercased().split(whereSeparator:{!$0.isLetter}).joined(separator:" ")
        switch key {
        case "finish setting up my entire app","complete missing setup":return .begin(.setup)
        case "take me through every feature","complete everything":return .begin(.all)
        case "ask me everything you need to know","start my personal interview":return .begin(.interview)
        case "test everything i have not tested","test everything":return .begin(.tests)
        case "fix everything broken","repair failures":return .begin(.failures)
        case "connect all available services":return .begin(.services)
        case "show me what requires my involvement","continue where we stopped","continue testing","resume guidance":return .resume
        case "complete everything possible independently","run automatic diagnostics":return .begin(.automatic)
        case "skip this requirement","skip this question":return .skip
        case "return to the previous question","change my previous answer":return .previous
        case "pause guidance":return .pause
        case "retry this requirement":return .retry
        default:return nil
        }
    }
}

struct GuideSession:Codable {
    var mode = GuideMode.all
    var current:String?
    var trail = [String]()
    var deferred = Set<String>()
    var reviewed = Set<String>()
    var selection = Set<String>()
    var route = 0
    var build = ""
    var comment = ""
    var paused = false
    var attempts = [String:Int]()
    var preferred = Set<Int>()
    var minutes = 5
    // Presentation intent belongs to this process, never to a restored ledger.
    func presentsGuide(requested:Bool,resolvedID:String?) -> Bool {
        requested && !paused && current != nil && current == resolvedID
    }
    mutating func migrate(_ version:String) {
        if build != version { reviewed.removeAll();attempts.removeAll();build = version }
    }
    mutating func advance(deferItem:Bool) {
        if let key = current {
            if deferItem { deferred.insert(key);reviewed.remove(key) } else { reviewed.insert(key);deferred.remove(key) }
            if trail.last != key { trail.append(key) }
        }
        current = nil;comment = ""
    }
    mutating func previous() {
        guard let last = trail.popLast() else { return }
        deferred.remove(last);reviewed.remove(last);current = last;comment = ""
    }
    static func critical(_ item:VerificationItem) -> Bool {
        ["auto.Storage","auto.Access","auto.Missions","setup.12","connection.server","connection.vault"].contains(item.id) ||
        ["Security","Storage"].contains(item.kind)
    }
    static func duration(_ item:VerificationItem) -> Int {
        if item.kind == "Endurance" { return max(1,((Int(item.id.dropFirst(9)) ?? 60)+59)/60) }
        if item.kind == "Connection" { return 5 }
        if item.kind == "Workspace" || item.kind == "Mission scenario" { return 4 }
        return item.kind == "Diagnostic" || item.kind == "Interview" ? 1 : 2
    }
    static func userFacing(_ item:VerificationItem) -> Bool {
        ["Workspace","Diagnostic","Interview","Setup path","Connection","Connection check","Integration scenario","Agent","Character observation","Mission scenario","Alert observation","Endurance"].contains(item.kind)
    }
    func queue(_ items:[VerificationItem],ledger:VerificationLedger,setup:[String:SetupState],draft:String? = nil) -> [String] {
        let delta = ledger.changes.last
        let changed = Set((delta?.added ?? [])+(delta?.modified ?? []))
        var scores = [String:Int](), order = [String:Int](), dependencies = [String:[String]]()
        for (n,item) in items.enumerated() {
            let key = item.id
            let verdict = ledger.verdict(key)
            let failed = verdict == .fail || verdict == .blocked
            let config = setup[key] ?? ledger.setup[key] ?? .required
            let personal = key.hasPrefix("life.")
            let needsSetup = personal || key.hasPrefix("setup.")
            let service = item.kind == "Connection" || item.kind == "Connection check"
            guard !deferred.contains(key), verdict != .exempt else { continue }
            if needsSetup && (config == .ready || config == .exempt) && !failed { continue }
            if !needsSetup && verdict == .pass { continue }
            if config == .exempt && service { continue }
            if !Self.userFacing(item) && item.fieldLine == nil && !failed && !selection.contains(key) { continue }
            let important = Self.critical(item)
            let cost = Self.duration(item)
            switch mode {
            case .all,.sequential:break
            case .interview:guard personal else { continue }
            case .setup:guard needsSetup || (service && config != .ready) else { continue }
            case .tests:guard !needsSetup else { continue }
            case .failures:guard failed || verdict == .retest else { continue }
            case .services:guard service else { continue }
            case .changes:guard changed.contains(key) || verdict == .retest else { continue }
            case .workspace:guard item.route == route else { continue }
            case .quick:guard cost <= minutes else { continue }
            case .critical:guard important || verdict == .fail else { continue }
            case .custom:guard selection.contains(key) else { continue }
            case .automatic:guard item.kind == "Diagnostic" && !failed else { continue }
            }
            var score = important ? 200 : 0
            if verdict == .fail { score += 160 }
            if verdict == .retest { score += 40 }
            if verdict == .blocked { score -= 70 }
            if let route = item.route,preferred.contains(route) { score += 60 }
            if personal { score += 35 }
            if item.kind == "Diagnostic" && !failed { score += 400 }
            if key == draft { score += 1000 }
            scores[key] = mode == .sequential ? 0 : score-cost
            order[key] = n
            var deps = item.dependencies
            if item.kind == "Connection check" || item.kind == "Integration scenario" {
                let parent = key.split(separator:".").prefix(2).joined(separator:".")
                if ledger.setup[parent] == .exempt { scores[key] = nil;continue }
                deps.append(parent)
            }
            if key.hasPrefix("crew.") && item.kind == "Agent capability" { deps.append(key.split(separator:".").prefix(2).joined(separator:".")) }
            dependencies[key] = deps
        }
        for list in dependencies.values {
            for d in list where scores[d] != nil && mode != .sequential { scores[d,default:0] += 1 }
        }
        let ranked = scores.keys.sorted {
            let a = scores[$0,default:0], b = scores[$1,default:0]
            return a == b ? order[$0,default:0] < order[$1,default:0] : a > b
        }
        var result = [String](),seen = Set<String>()
        for root in ranked {
            var stack = [(root,false)]
            while let (id,finish) = stack.popLast() {
                if finish { result.append(id);continue }
                guard scores[id] != nil,seen.insert(id).inserted else { continue }
                stack.append((id,true))
                for dep in (dependencies[id] ?? []).reversed() { stack.append((dep,false)) }
            }
        }
        return result
    }
}
