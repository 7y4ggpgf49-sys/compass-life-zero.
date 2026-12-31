import Foundation
@main struct StudioLayoutTest {
    static func presentationTests() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var theme = StudioTheme()
        for density in StudioDensity.allCases {
            theme.density = density
            let data = try encoder.encode(theme)
            let copy = try decoder.decode(StudioTheme.self,from:data)
            precondition(copy == theme && copy.density == density)
            if density != .spacious {
                let fields = try JSONSerialization.jsonObject(with:data) as? [String:Any]
                precondition(fields?["spacious"] == nil)
                precondition(fields?["compact"] as? Bool == (density == .compact))
            }
            for large in [false,true] {
                let metrics = StudioPresentation(theme,dark:false,largeType:large,highContrast:false,
                    reduceTransparency:false,reduceMotion:false)
                precondition(metrics.dense == (density == .compact && !large))
                precondition(metrics.minimumRow >= 44)
                precondition(metrics.rowGap >= 0)
                if large { precondition(metrics.minimumRow >= 60 && metrics.spacing >= 18) }
                if density == .spacious { precondition(metrics.minimumRow >= 56 && metrics.rowGap >= 4) }
            }
        }
        theme.density = .spacious
        theme.spacing = 30
        precondition(StudioPresentation(theme,dark:false,largeType:true,highContrast:false,
            reduceTransparency:false,reduceMotion:false).spacing == 30)
        for name in StudioTheme.names {
            let preset = StudioTheme.preset(name)
            for flags in 0..<32 {
                let dark = flags&1 != 0,large = flags&2 != 0,increased = flags&4 != 0
                let opaque = flags&8 != 0,reduced = flags&16 != 0
                let p = StudioPresentation(preset,dark:dark,largeType:large,highContrast:increased,
                    reduceTransparency:opaque,reduceMotion:reduced)
                precondition(p.opaque == (increased || opaque || preset.contrast))
                precondition(p.decorativeMotion == (!p.opaque && !reduced))
                let threshold = increased || preset.contrast ? 7.0 : 4.5
                for background in dark ? [0,0x1C1C1E,0x2C2C2E] : [0xFFFFFF,0xF2F2F7] {
                    precondition(StudioPresentation.ratio(p.accent,background) >= threshold)
                }
            }
        }
        for rgb in stride(from:0,through:0xffffff,by:0x010101) {
            for dark in [false,true] {
                let back = dark ? 0x2C2C2E : 0xF2F2F7
                let adjusted = StudioPresentation.readable(rgb,dark:dark,enhanced:false)
                precondition(StudioPresentation.ratio(adjusted,back)>=4.5)
                if StudioPresentation.ratio(rgb,back)>=4.5 { precondition(rgb == adjusted) }
            }
        }
        print("PASS • 384 preset and accessibility combinations, 512 neutral tints, density migration and row minimums")
    }
    static func main() throws {
        try presentationTests()
        let routes = Set(1...68)
        precondition(StudioHistory.diagnostic())
        precondition(StudioLayout.request("Preview layout use Aurora.") == "use Aurora")
        precondition(StudioLayout.request("Do not preview layout use Aurora") == nil)
        var history = StudioHistory()
        var layout = StudioLayout()
        let initial = history.current?.id
        precondition(StudioTheme.names.count == 12 && StudioFace.allCases.count == 8)
        for name in StudioTheme.names {
            try layout.propose("use "+name)
            try history.append(layout,expected:history.current?.id,routes:routes)
        }
        for face in StudioFace.allCases {
            try layout.propose("switch to "+face.rawValue)
            precondition(layout.face == face)
            try history.append(layout,expected:history.current?.id,routes:routes)
        }
        precondition(history.revisions.count == 12)
        try layout.propose("open Work dashboard")
        try layout.propose("move Friday first")
        precondition(layout.selected == 2 && layout.board.cards.first == .friday)
        history.cursor -= 2
        try history.append(layout,expected:history.current?.id,routes:routes)
        precondition(history.revisions.count == 11 && history.current?.layout == layout)
        do { try history.append(layout,expected:initial,routes:routes); fatalError() } catch StudioIssue.changed {}
        func reject(_ modify:(inout StudioLayout)->Void) {
            var candidate = layout
            modify(&candidate)
            precondition((try? candidate.validate(routes)) == nil)
        }
        reject { $0.local["Unregistered"] = StudioTheme() }
        reject { $0.tabs = [0,1,1,3,4] }
        reject { $0.tools = [999] }
        reject { $0.local["69"] = StudioTheme() }
        var activity = StudioTheme()
        activity.density = .spacious
        activity.quick = [68]
        layout.local["68"] = activity
        try layout.validate(routes)
        precondition(layout.resolved("68",focus:false,quiet:false,saving:false,battery:nil) == activity)
        reject { $0.batteryLimit = -1 }
        layout.batteryLimit = 20
        layout.quietPreset = true
        layout.workoutPreset = true
        layout.focusPreset = true
        precondition(layout.resolved("Home",focus:true,quiet:true,saving:false,battery:20) == .preset("Midnight Black"))
        precondition(layout.resolved("Home",focus:true,quiet:true,saving:false,battery:nil) == .preset("Deep Ocean"))
        precondition(layout.resolved("Workout",focus:false,quiet:false,saving:false,battery:75) == .preset("Executive"))
        reject { $0.global.radius = .nan }
        reject { $0.global.spacious = true; $0.global.compact = true }
        reject { $0.boards[0].cards = [.day,.day] }
        reject { $0.boards = [] }
        reject { $0.boards[0].steps = [.tasks,.tasks] }
        layout.boards[0].steps = [.goals,.focus,.workflows]
        let restored = try JSONDecoder().decode(StudioLayout.self,from:JSONEncoder().encode(layout))
        precondition(restored.boards[0].steps == [.goals,.focus,.workflows])
        precondition((try? layout.propose("launch external code")) == nil)
        print("PASS • Studio presets, modes, boards, validation, history recovery and stale edits")
    }
}
