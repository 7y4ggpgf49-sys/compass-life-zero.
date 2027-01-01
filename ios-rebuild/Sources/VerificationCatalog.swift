import Foundation

enum VerificationCatalog {
    static let probes = ["Missions":"Verify an isolated task and recorded net flow across encrypted checkpoints","Storage":"Reopen a temporary database after rollback","Friday":"Check local command routing, setup and dialogue","Catalog":"Validate all workspace routes and guides","Studio":"Restore isolated layout history","Access":"Validate alert destinations"]
    static let sections:[(String,Int?)] = [
        ("Personal profile and life goals",26),("Income, bills and savings",21),("Health, nutrition and sleep",27),
        ("Work and daily routines",35),("Calendar and Reminders",17),("Health and Watch access",nil),
        ("Email and banking",nil),("AI and server access",nil),("Friday voice and appearance",nil),
        ("Approval and autonomy",nil),("Notifications and background",nil),("Dashboard and navigation",nil),
        ("Privacy and backups",nil),("Workspaces and tools",nil),("Automations",25),("Rendering and performance",nil)]
    static func supplemental() -> [VerificationItem] {
        func row(_ id:String,_ title:String,_ kind:String,_ source:String,_ route:Int? = nil) -> VerificationItem {
            VerificationItem(id:id,title:title,kind:kind,source:source,revision:title,route:route,dependencies:id.hasPrefix("life.") ? ["type:Sources/LifeInterview.LifeSchema"] : [])
        }
        var list = Self.probes.keys.sorted().map { row("auto."+$0,Self.probes[$0] ?? $0,"Diagnostic","StabilityDesk.swift") }
        list += GuidedChecks.items
        for role in CrewRole.catalog {
            list.append(row("crew."+role.id,role.name+" • local source readback","Agent","MissionEngine.swift",10))
            for tool in role.tools { list.append(row("crew."+role.id+"."+tool.rawValue,role.name+" • "+tool.rawValue,"Agent capability","MissionPolicy.swift",10)) }
        }
        for (i,pair) in Self.sections.enumerated() { list.append(row("setup.\(i)",pair.0,"Setup path","VerificationCenter.swift",pair.1)) }
        for field in LifeSchema.fields { list.append(row("life."+field.id,field.prompt,"Interview","LifeInterview.swift")) }
        for adapter in ConnectionAdapter.allCases {
            if adapter.probe != nil {
                list.append(row(adapter.id+".probe",adapter.title+" • probe response","Connection check","ConnectionEngine.swift"))
            }
            list.append(row(adapter.id,adapter.title,"Connection","ConnectionAdapter.swift"))
            for op in ["Relaunch","Device restart","Compatible update","Permission changes","Offline recovery","Account isolation","Revocation","Duplicate protection"] {
                list.append(row(adapter.id+"."+op,adapter.title+" • "+op,"Integration scenario","ConnectionAdapter.swift"))
            }
        }
        for seconds in StorageExercise.durations {
            list.append(row("duration."+String(seconds),"Continuous isolated storage • "+String(seconds)+" seconds","Endurance","StabilityDesk.swift"))
        }
        for aspect in ["Scheduled","Delivered","Visible on lock screen","Sound","Haptics","Deep link","Mirrored on Watch"] {
            list.append(row("notification."+aspect,aspect,"Alert observation","StabilityDesk.swift"))
        }
        return list
    }
}
