import Foundation

enum StudioIssue:LocalizedError {
    case invalid, changed, unavailable
    var errorDescription:String? {
        switch self {
        case .invalid:return "This layout contains an invalid value, duplicate or unavailable component."
        case .changed:return "The layout changed in another editor. Reload before saving."
        case .unavailable:return "Layout storage could not be read. Unlock and retry. Existing files are preserved."
        }
    }
}

enum StudioLook:String,Codable,CaseIterable {
    case system = "System", light = "Light", dark = "Dark", black = "Pure black", automatic = "Day and night"
}
enum StudioFace:String,Codable,CaseIterable {
    case standard = "Conversation", singularity = "Singularity", voice = "Voice", commands = "Command Center"
    case minimal = "Minimal", orbit = "Orbit", memory = "Memory", custom = "Custom"
}
enum StudioTransition:String,Codable,CaseIterable { case flow = "Flow", quick = "Quick", none = "Instant" }
enum StudioChart:String,Codable,CaseIterable { case bars = "Bars", line = "Line", area = "Area" }
enum StudioCard:String,Codable,CaseIterable {
    case day = "Day ring", friday = "Friday", summaries = "Money and wellness", links = "Quick links"
    case totals = "Workload", focus = "Today’s tasks", goals = "Goal", trends = "Task chart", shortcuts = "Workspace dock"
}
enum StudioDensity:String,Codable,CaseIterable {
    case compact = "Compact", standard = "Standard", spacious = "Spacious"
}

/// Derived presentation values are never persisted over the user's choices.
/// The two reference surfaces model grouped and elevated system backgrounds.
struct StudioPresentation:Equatable {
    let accent:Int
    let spacing:Double
    let minimumRow:Double
    let rowGap:Double
    let dense:Bool
    let opaque:Bool
    let emphasized:Bool
    let decorativeMotion:Bool

    init(_ theme:StudioTheme,dark:Bool,largeType:Bool,highContrast:Bool,
         reduceTransparency:Bool,reduceMotion:Bool) {
        emphasized = highContrast || theme.contrast
        opaque = emphasized || reduceTransparency
        decorativeMotion = !opaque && !reduceMotion
        dense = theme.density == .compact && !largeType
        let expanded = theme.density == .spacious
        minimumRow = largeType ? 60 : (expanded ? 56 : 44)
        let base = min(30,max(6,theme.spacing))
        let lower:Double = largeType ? 18 : (expanded ? 20 : 6)
        spacing = min(30,max(lower,base+(expanded ? 6 : 0)))
        rowGap = dense ? 0 : max(largeType ? 6 : 0,spacing-16)
        accent = Self.readable(theme.accent,dark:dark,enhanced:emphasized)
    }

    private static func luminance(_ rgb:Int) -> Double {
        func linear(_ n:Int) -> Double {
            let c = Double(n & 255)/255
            return c <= 0.04045 ? c/12.92 : pow((c+0.055)/1.055,2.4)
        }
        return 0.2126*linear(rgb>>16)+0.7152*linear(rgb>>8)+0.0722*linear(rgb)
    }
    static func ratio(_ a:Int,_ b:Int) -> Double {
        let x = luminance(a),y = luminance(b)
        return (max(x,y)+0.05)/(min(x,y)+0.05)
    }
    static func readable(_ rgb:Int,dark:Bool,enhanced:Bool) -> Int {
        let back = dark ? 0x2C2C2E : 0xF2F2F7
        let target = enhanced ? 7.0 : 4.5
        guard ratio(rgb,back)<target else { return rgb }
        // Preserve hue by finding the smallest mix toward white or black
        // that meets the text contrast target on the reference surface.
        func mix(_ amount:Int) -> Int {
            func channel(_ n:Int) -> Int {
                ((n & 255)*(255-amount)+(dark ? amount*255 : 0)+127)/255
            }
            return channel(rgb>>16)*65536+channel(rgb>>8)*256+channel(rgb)
        }
        var low = 0,high = 255
        while low<high {
            let mid = (low+high)/2
            if ratio(mix(mid),back)>=target { high = mid } else { low = mid+1 }
        }
        return mix(high)
    }
}

struct StudioTheme:Codable,Equatable {
    var look = StudioLook.system
    var accent = 0x007AFF
    var secondary = 0x5856D6
    var backdrop = 0x0E2340
    var colorWash = 0.0
    var gradient = 0.15
    var glassTint = 0.0
    var clarity:Double?
    var material = 0
    var border = true
    var refraction = true
    var radius = 20.0
    var spacing = 16.0
    var shadow = 0.0
    var depth = 6.0
    var textScale = 0
    var strong = false
    var contrast = false
    var symbol = 1
    var filled = false
    // Keep the original compact key readable by earlier personal builds.
    var compact = false
    var spacious:Bool?
    var density:StudioDensity {
        get { compact ? .compact : spacious == true ? .spacious : .standard }
        set {
            compact = newValue == .compact
            spacious = newValue == .spacious ? true : nil
        }
    }
    var largeHeader = false
    var animated = false
    var particles = false
    var speed = 1.0
    var dim = 0.35
    var blur = 0.0
    var photo:UUID?
    var feedback = 1
    var transition:StudioTransition?
    var chart = StudioChart.bars
    var quick:[Int] = []
    func validate(_ routes:Set<Int>) throws {
        guard !(compact && spacious == true),[accent,secondary,backdrop].allSatisfy({(0...0xFFFFFF).contains($0)}),
              [colorWash,gradient,glassTint,clarity ?? 0,shadow,dim].allSatisfy({(0.0...1).contains($0)}),
              (0...2).contains(material),(0...2).contains(feedback),(0...2).contains(textScale),
              (0...2).contains(symbol),(4...36).contains(radius),(6...30).contains(spacing),
              (0...15).contains(depth),(0.5...2).contains(speed),(0...24).contains(blur),
              quick.count <= 8,Set(quick).count == quick.count,Set(quick).isSubset(of:routes)
        else { throw StudioIssue.invalid }
    }
    static let names = ["Apple Clear Glass","Midnight Black","Black and Gold","Frosted Glass","Minimal Monochrome","Graphite","Deep Ocean","Aurora","Cosmic","Executive","High Contrast","Custom"]
    static func preset(_ name:String) -> Self {
        var t = Self()
        switch name {
        case "Midnight Black": t.look = .black; t.accent = 0x76BCFF; t.gradient = 0
        case "Black and Gold": t.look = .black; t.accent = 0xFFCB65; t.secondary = 0xC98A25; t.glassTint = 0.08
        case "Frosted Glass": t.material = 2; t.clarity = 0.48; t.secondary = 0x3A99BC; t.shadow = 0.13
        case "Minimal Monochrome": t.accent = 0x73737C; t.secondary = 0x78787C; t.gradient = 0; t.radius = 8; t.border = false; t.refraction = false
        case "Graphite": t.look = .dark; t.accent = 0xA6C1D7; t.backdrop = 0x303033; t.colorWash = 0.8; t.gradient = 0.06
        case "Deep Ocean": t.look = .dark; t.accent = 0x55DEEF; t.secondary = 0x145EB8; t.backdrop = 0x04132C; t.colorWash = 1; t.gradient = 0.32
        case "Aurora": t.look = .dark; t.accent = 0x6DFFD1; t.secondary = 0xB36CFF; t.gradient = 0.34; t.animated = true
        case "Cosmic": t.look = .dark; t.accent = 0xC9ACFF; t.secondary = 0x3842C5; t.backdrop = 0x130D2B; t.colorWash = 1; t.particles = true
        case "Executive": t.look = .light; t.accent = 0x104473; t.secondary = 0x086355; t.radius = 12; t.compact = true; t.strong = true
        case "High Contrast": t.contrast = true; t.strong = true; t.gradient = 0; t.textScale = 1; t.refraction = false
        case "Custom": t.accent = 0x117E75; t.secondary = 0xD29059; t.radius = 24
        default:break
        }
        return t
    }
}

enum StudioCheck:String,CaseIterable,Codable {
    case tasks = "Urgent tasks", goals = "Goal progress", focus = "Focus timer"
    case workflows = "Background workflows", navigation = "Pinned pages"
}
struct StudioBoard:Codable,Equatable,Identifiable {
    var id = UUID()
    var title:String
    var cards:[StudioCard]
    var expanded:Set<StudioCard> = []
    var links:[Int] = []
    var checks:[StudioCheck]? = nil
    var steps:[StudioCheck] {
        get { checks ?? [] }
        set { checks = newValue.isEmpty ? nil : newValue }
    }
    static let original:[StudioCard] = [.day,.friday,.summaries,.links,.totals,.focus,.goals]
    static var defaults:[Self] {
        [.init(title:"Home",cards:original),.init(title:"Morning",cards:[.day,.focus,.links,.friday]),
         .init(title:"Work",cards:[.shortcuts,.trends,.focus],links:[35,29,15,17]),
         .init(title:"Financial",cards:[.shortcuts,.summaries],links:[21,37,40,63]),
         .init(title:"Fitness",cards:[.shortcuts,.day,.goals],links:[27,8,5]),
         .init(title:"Evening",cards:[.goals,.trends,.shortcuts],links:[48,8,49])]
    }
    func validate(_ routes:Set<Int>) throws {
        guard Set(steps).count == steps.count,StudioLayout.validName(title),!cards.isEmpty,Set(cards).count == cards.count,
              expanded.isSubset(of:cards),links.count <= 12,Set(links).count == links.count,
              Set(links).isSubset(of:routes) else { throw StudioIssue.invalid }
    }
}

struct StudioLayout:Codable,Equatable {
    var global = StudioTheme()
    var local = [String:StudioTheme]()
    var library = [String:StudioTheme]()
    var tabs = [0,1,2,3,4]
    var face = StudioFace.standard
    var tools:[Int] = [15,17,19,10,50,66]
    var boards = StudioBoard.defaults
    var selected = 0
    var conserve = false
    var focusPreset = false
    var quietPreset:Bool?
    var workoutPreset:Bool?
    var batteryLimit:Int?
    func resolved(_ key:String,focus:Bool,quiet:Bool,saving:Bool,battery:Int?) -> StudioTheme {
        if saving && conserve { return .preset("Midnight Black") }
        if let battery,let limit = batteryLimit,battery >= 0,battery <= limit { return .preset("Midnight Black") }
        if quiet && quietPreset == true { return .preset("Deep Ocean") }
        if focus && focusPreset { return .preset("Minimal Monochrome") }
        if key == "Workout" && workoutPreset == true { return .preset("Executive") }
        return local[key] ?? global
    }
    var board:StudioBoard { boards.indices.contains(selected) ? boards[selected] : StudioBoard(title:"Home",cards:StudioBoard.original) }
    static func validName(_ name:String) -> Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count <= 42 &&
        name.rangeOfCharacter(from:.controlCharacters) == nil
    }
    func validate(_ routes:Set<Int>) throws {
        let keys = Set(routes.map(String.init)+["Home","Planner","Assistant","More","Settings","Life","Missions"])
        guard [0,10,20,30].contains(batteryLimit ?? 0),Set(local.keys).isSubset(of:keys),library.count <= 24,
              library.keys.allSatisfy(Self.validName),tabs.sorted() == [0,1,2,3,4],
              boards.indices.contains(selected),boards.count <= 16,Set(boards.map(\.id)).count == boards.count,
              Set(boards.map{$0.title.lowercased()}).count == boards.count,
              tools.count <= 8,Set(tools).count == tools.count,Set(tools).isSubset(of:routes)
        else { throw StudioIssue.invalid }
        try global.validate(routes)
        for item in local.values { try item.validate(routes) }
        for item in library.values { try item.validate(routes) }
        for board in boards { try board.validate(routes) }
    }
    static func request(_ input:String) -> String? {
        let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
        let prefix = "preview layout "
        guard text.count <= 180,text.lowercased().hasPrefix(prefix) else { return nil }
        return String(text.dropFirst(prefix.count)).trimmingCharacters(in:CharacterSet(charactersIn:".!"))
    }
    // Friday produces a proposal locally from an allowlist. It never runs source text.
    mutating func propose(_ words:String) throws {
        let title = words.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        if let preset = StudioTheme.names.first(where:{"use "+$0.lowercased() == title}) { global = .preset(preset);return }
        if let mode = StudioFace.allCases.first(where:{"switch to "+$0.rawValue.lowercased() == title || "switch to "+$0.displayName.lowercased() == title}) { face = mode;return }
        if let i = boards.firstIndex(where:{"open "+$0.title.lowercased()+" dashboard" == title}) { selected = i;return }
        for part in StudioCard.allCases {
            let label = part.rawValue.lowercased()
            if ["hide "+label,"show "+label,"move "+label+" first"].contains(title) {
                var b = board
                b.cards.removeAll{$0 == part}
                if title.hasPrefix("hide ") { b.expanded.remove(part) }
                else if title.hasPrefix("show ") { b.cards.append(part) }
                else { b.cards.insert(part,at:0) }
                guard !b.cards.isEmpty,boards.indices.contains(selected) else { throw StudioIssue.invalid }
                boards[selected] = b;return
            }
        }
        throw StudioIssue.invalid
    }
}

struct StudioRevision:Codable,Equatable,Identifiable {
    var id = UUID()
    var date = Date()
    var layout:StudioLayout
}
struct StudioHistory:Codable {
    var version = 1
    var revisions = [StudioRevision(layout:StudioLayout())]
    var cursor = 0
    var current:StudioRevision? { revisions.indices.contains(cursor) ? revisions[cursor] : nil }
    func validate(_ routes:Set<Int>) throws {
        guard version == 1,current != nil,revisions.count <= 12,Set(revisions.map(\.id)).count == revisions.count else { throw StudioIssue.invalid }
        for r in revisions { try r.layout.validate(routes) }
    }
    mutating func append(_ layout:StudioLayout,expected:UUID?,routes:Set<Int>) throws {
        guard let current,expected == current.id else { throw StudioIssue.changed }
        try layout.validate(routes)
        if layout == current.layout { return }
        revisions = Array((Array(revisions.prefix(cursor+1)) + [StudioRevision(layout:layout)]).suffix(12))
        cursor = revisions.count-1
    }
    static func diagnostic() -> Bool {
        var h = Self()
        let routes = Set(1...68)
        do {
            guard let r = h.current else { return false }
            var l = r.layout
            try l.propose("use Deep Ocean")
            try h.append(l,expected:r.id,routes:routes)
            let loaded = try JSONDecoder().decode(Self.self,from:JSONEncoder().encode(h))
            try loaded.validate(routes)
            h.cursor = 0
            return loaded.current?.layout == l && h.current?.id == r.id
        } catch { return false }
    }
}

extension StudioFace { var displayName:String { self == .singularity ? "Living Intelligence" : rawValue } }
