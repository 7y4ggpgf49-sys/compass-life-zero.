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
    var humanPassRestriction:String? {
        if ["Diagnostic","Endurance","Connection check"].contains(kind) {
            return "Run the registered diagnostic. Only a measured result can pass this check."
        }
        if ["asset","gait","hair","face","body","light","speech"].contains(where:{ id == "guided."+$0 }) {
            return "Human character acceptance requires the approved rig. The current energy fallback cannot pass."
        }
        return nil
    }
    var expected:String {
        if let detail = GuidedChecks.details(id) { return detail.1 }
        switch kind {
        case "Endurance": return "Continuous foreground storage cycles reopen matching isolated records without errors. Interrupted sessions require a new continuous run. This does not verify physical display performance."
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
        // A reverse-ordered chain previously scanned the entire registry
        // once per hop. Traverse each affected dependency edge just once.
        if !affected.isEmpty && !versions.isEmpty {
            var dependents = [String:[String]]()
            for item in items {
                for key in item.dependencies { dependents[key,default:[]].append(item.id) }
            }
            var frontier = Array(affected)
            while let key = frontier.popLast() {
                for child in dependents[key] ?? [] where affected.insert(child).inserted {
                    frontier.append(child)
                }
            }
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
        ("F19.01","Launch inactive","NativeDestinations.CompassDestinations","Cold launch with guidance paused.","The workspace is immediately usable."),
        ("F19.02","Confirm no banner","NativeDestinations.CompassDestinations","Reopen with unfinished setup.","No setup strip appears."),
        ("F19.03","Confirm no orb","NativeDestinations.CompassDestinations","Wait one minute without interacting.","There is no avatar or touch interceptor."),
        ("F19.04","Confirm no top gap","NativeDestinations.CompassDestinations","Compare header position with and without a dismissed reply.","The original safe area returns."),
        ("F19.05","Scroll primary pages","NativeDestinations.CompassDestinations","Scroll each of Today, Life, Friday, Missions and Search.","Content reaches its first and last item."),
        ("F19.06","Verify unobstructed scrolling","NativeDestinations.CompassDestinations","Swipe where Friday previously floated.","The list scrolls and taps reach their intended destinations."),
        ("F19.07","Present and dismiss keyboard","NativeDestinations.CompassDestinations","Type a disposable question, dismiss and reopen the keyboard.","The draft remains editable."),
        ("F19.08","Verify unobstructed input","NativeDestinations.CompassDestinations","Check Send and Cancel above the keyboard.","Both targets remain visible and tappable."),
        ("F19.09","Navigate primary tabs","NativeDestinations.CompassDestinations","Visit all five tabs twice with different open pages.","Tab order and navigation histories persist."),
        ("F19.10","Open Friday manually","NativeDestinations.CompassDestinations","Select Friday from Life.","The existing session opens."),
        ("F19.11","Test listening","FridayTouch.FridaySurface","With microphone permission, start voice input and then stop.","Listening reflects capture and ends on stop."),
        ("F19.12","Test reasoning","FridayTouch.FridaySurface","Submit a local question that requires processing.","Any thinking label follows actual pending work and clears."),
        ("F19.13","Verify actual speech reactivity","FridayTouch.FridaySurface","Play a nonprivate reply, pause and interrupt playback.","Activity follows measured audio or speech timing and stops with playback."),
        ("F19.14","Expand","FridayTouch.FridaySurface","Expand a compact reply.","The same message is available in Friday."),
        ("F19.15","Minimize","FridayTouch.FridaySurface","Use Minimize Friday.","The prior workspace is restored."),
        ("F19.16","Verify continuity","FridayTouch.FridaySurface","Ask a follow-up about the test message.","History retains both messages once."),
        ("F19.17","Start guidance","VerificationCenter.GuidePresenter","Start a guided session in Verification.","Only one guide is shown."),
        ("F19.18","Verify exact navigation","VerificationCenter.GuidePresenter","Choose a supported Life field.","The exact requested field is reached."),
        ("F19.19","Verify highlighting","VerificationCenter.GuidePresenter","Scroll and rotate with the field selected.","The highlight tracks the field."),
        ("F19.20","Pause guidance","VerificationCenter.GuidePresenter","Pause from the session controls.","The pending requirement is saved."),
        ("F19.21","Verify guidance disappears","VerificationCenter.GuidePresenter","Switch tabs after pausing.","No idle guide or spacer remains."),
        ("F19.22","Resume guidance","VerificationCenter.GuidePresenter","Resume through Verification.","The same unresolved requirement returns."),
        ("F19.23","Complete guided work","VerificationCenter.GuidePresenter","Confirm a reversible local setup answer and reopen its editor.","The stored value matches the answer."),
        ("F19.24","Verify automatic dismissal","VerificationCenter.GuidePresenter","Finish the last item in a one-item session.","Guidance closes without covering the workspace."),
        ("F19.25","Start real authorized autonomous operation","NativeDestinations.MissionsDestination","Run an authorized local read-only mission on isolated data.","A genuine assignment is recorded."),
        ("F19.26","Inspect progress","NativeDestinations.MissionsDestination","Compare activity with the mission timeline.","Only recorded stages or indeterminate work appear."),
        ("F19.27","Verify completion","NativeDestinations.MissionsDestination","Open the result and compare against the source.","A verified result has matching evidence."),
        ("F19.28","Verify indicator removal","NativeDestinations.MissionsDestination","Return to Today after completion.","No stale progress remains and history is available."),
        ("F19.29","Enter cinema","GravityPreview.PresenceStage","In Friday, tap Open cinematic Friday. Compare the session before and after opening it.","The dedicated environment opens with the same session. Energy alone does not pass cinematic character acceptance."),
        ("F19.30","Exit cinema","GravityPreview.PresenceStage","Dismiss Presentation.","The previous workspace remains interactive."),
        ("F19.31","Confirm no residual object","GravityPreview.PresenceStage","Switch to Search and scroll.","No residual projection or invisible gesture layer remains."),
        ("F19.32","Check light appearance","NativeDestinations.CompassDestinations","Select light appearance and display a reply.","Text and controls remain legible."),
        ("F19.33","Check dark appearance","NativeDestinations.CompassDestinations","Select dark appearance and display a reply.","Text and controls remain legible."),
        ("F19.34","Check Reduce Motion","NativeDestinations.CompassDestinations","Enable Reduce Motion and switch presentations.","No uncontrolled movement occurs."),
        ("F19.35","Check accessibility sizes","NativeDestinations.CompassDestinations","Use largest accessibility type with VoiceOver.","All essential actions remain reachable and labelled."),
        ("F19.36","Check different iPhone dimensions","NativeDestinations.CompassDestinations","Repeat on compact and large iPhones in both orientations.","No clipped controls or unsafe-area collisions occur."),
        ("F19.37","Interrupt activity","NativeDestinations.CompassDestinations","Interrupt a spoken reply and start another.","The previous audio ends without overlapping speech."),
        ("F19.38","Reopen Compass","NativeDestinations.CompassDestinations","Background, then immediately reopen.","The app resumes without forced guidance or repeated greetings."),
        ("F19.39","Verify memory and conversation restoration","NativeDestinations.CompassDestinations","Save a unique local conversation, terminate and relaunch.","History and authorized recall preserve the actual turn."),
        ("F19.40","Measure endurance, battery and thermal behavior","NativeDestinations.CompassDestinations","Measure 30 seconds, 2, 5, 15 and 30 minutes of use. Attach battery, memory, display and thermal traces.","Record device, duration and observed stalls. Require evidence of stable interaction and 60 FPS on supported hardware."),
        ("transfer","Purposeful energy travel","FridayFlight.FridayFlight","Open the dedicated presentation. Test energy transitions, then leave the stage and start guidance.","Cinematic transfers stay within the stage. No floating object follows during ordinary use."),
        ("placement","Workspace clearance","FridayTouch.FridaySurface","Switch tabs, open and dismiss the keyboard, then rotate the phone. Repeat with Reduce Motion.","No idle overlay or clipped edges. Touch and keyboard controls remain available."),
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
        ("travel","Navigation and placement","FridayLivingLayer.FridayLivingLayer","Start a draft. Open Reply, rotate and switch workspace, then return.","Targets remain accessible above the keyboard and the draft survives."),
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
        return VerificationItem(id:"guided."+key,title:title,kind:key.hasPrefix("F19.") ? "Presence review" : mission ? "Mission scenario" : "Character observation",source:String(source.prefix(while:{$0 != "."}))+".swift",revision:step+outcome,route:mission ? 10 : nil,dependencies:["type:Sources/"+source])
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
        ["Workspace","Diagnostic","Interview","Setup path","Connection","Connection check","Integration scenario","Agent","Character observation","Presence review","Mission scenario","Alert observation","Endurance"].contains(item.kind)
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

/// Persist the original exercise identity separately from time remaining.
/// A resumed run is useful for recovery evidence but cannot certify continuity.
struct StorageExercise:Codable,Equatable {
    static let durations = [30,120,300,900,1800,86400]
    let seconds:Int
    let build:String
    let batch:Int
    let rendering:Bool
    private(set) var remaining:Int
    private(set) var cycles = 0
    private(set) var resumes = 0
    private(set) var maxGapMS = 0
    private(set) var maxStoreMS = 0
    private(set) var maxMemoryMB:UInt64?
    private(set) var peakThermal = 0
    var key:String { "duration."+String(seconds) }
    var interval:Int { seconds == 86400 ? 60 : 1 }
    init?(seconds:Int,build:String,batch:Int,rendering:Bool) {
        guard Self.durations.contains(seconds),[32,1000].contains(batch),!build.isEmpty else { return nil }
        self.seconds = seconds
        self.build = build
        self.batch = batch
        self.rendering = rendering
        remaining = seconds
    }
    func resumable(on version:String) -> Bool {
        build == version && Self.durations.contains(seconds) && [32,1000].contains(batch) &&
        remaining > 0 && remaining <= seconds && (0...seconds).contains(cycles) && (0..<10000).contains(resumes)
    }
    mutating func resume(on version:String) -> Bool {
        guard resumable(on:version) else { return false }
        resumes += 1
        return true
    }
    mutating func record(remaining:Int,storeMS:Int,gapMS:Int,memoryMB:UInt64?,thermal:Int) {
        self.remaining = min(self.remaining,max(0,remaining))
        cycles += 1
        maxStoreMS = max(maxStoreMS,storeMS)
        maxGapMS = max(maxGapMS,gapMS)
        peakThermal = max(peakThermal,thermal)
        if let memoryMB { maxMemoryMB = max(maxMemoryMB ?? 0,memoryMB) }
    }
    func result(completed:Bool,failed:Bool) -> TestVerdict {
        if failed { return .fail }
        guard completed,remaining == 0,cycles > 0 else { return .blocked }
        guard resumes == 0, cycles >= seconds / interval / 2 else { return .retest }
        return .pass
    }
}

/// Bounds are conservative. Do not synthesize percentiles from bucket midpoints.
struct LatencyDistribution {
    private(set) var below = 0
    private(set) var over = 0
    private(set) var uncertain = 0
    mutating func add(lower:Double,upper:Double,count:Int,limit:Double) {
        guard count > 0,lower.isFinite,upper.isFinite,lower >= 0,upper >= lower,limit > 0 else { return }
        if lower >= limit { over += count }
        else if upper < limit { below += count }
        else { uncertain += count }
    }
    var summary:String {
        guard below+over+uncertain > 0 else { return "no samples" }
        return "\(below) below target • \(over) at or above • \(uncertain) inconclusive"
    }
}
