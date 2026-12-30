import Foundation
@main struct StudioLayoutTest {
    static func main() throws {
        let routes = Set(1...67)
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
        reject { $0.batteryLimit = -1 }
        layout.batteryLimit = 20
        layout.quietPreset = true
        layout.workoutPreset = true
        layout.focusPreset = true
        precondition(layout.resolved("Home",focus:true,quiet:true,saving:false,battery:20) == .preset("Midnight Black"))
        precondition(layout.resolved("Home",focus:true,quiet:true,saving:false,battery:nil) == .preset("Deep Ocean"))
        precondition(layout.resolved("Workout",focus:false,quiet:false,saving:false,battery:75) == .preset("Executive"))
        reject { $0.global.radius = .nan }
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
