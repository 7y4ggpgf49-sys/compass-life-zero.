import SwiftUI
import Charts
import SwiftData

struct StudioMove<Value:Equatable>:View {
    @Binding var items:[Value]
    let item:Value
    private func move(_ delta:Int) {
        guard let i = items.firstIndex(of:item),items.indices.contains(i+delta) else { return }
        var copy = items; copy.swapAt(i,i+delta); items = copy
    }
    var body:some View {
        Button("Move up",systemImage:"arrow.up") { move(-1) }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(items.first == item)
        Button("Move down",systemImage:"arrow.down") { move(1) }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(items.last == item)
    }
}
struct RouteSelection:View {
    @Binding var routes:[Int]
    let limit:Int
    let label:String
    var body:some View {
        DisclosureGroup(label) {
            ForEach(routes,id:\.self) { id in
                if let item = WorkspaceEntry.all.first(where:{$0.id == id}) {
                    HStack {
                        Text(item.title)
                        Spacer()
                        StudioMove(items:$routes,item:id)
                        Button("Remove",systemImage:"minus.circle") { routes.removeAll{$0 == id} }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
            }
            Menu("Add workspace") {
                ForEach(WorkspaceEntry.all.filter{ !routes.contains($0.id) }) { item in
                    Button(item.title) { routes.append(item.id) }
                }
            }.disabled(routes.count >= limit)
        }
    }
}
struct BoardEditor:View {
    @Binding var layout:StudioLayout
    @State private var title = ""
    private var board:Binding<StudioBoard> {
        Binding(get:{ layout.board },set:{ b in
            guard let i = layout.boards.firstIndex(where:{$0.id == b.id}) else { return }
            layout.boards[i] = b
        })
    }
    var body:some View {
        Picker("Home dashboard",selection:$layout.selected) {
            ForEach(layout.boards.indices,id:\.self) { i in Text(layout.boards[i].title).tag(i) }
        }
        DisclosureGroup("Arrange dashboard cards") {
            Text("Home visibility switches still apply. Money and wellness require separate opt-in. Expand a card for more spacing.").font(.footnote)
            ForEach(layout.board.cards,id:\.self) { card in
                HStack {
                    Text(card.rawValue)
                    Spacer()
                    StudioMove(items:board.cards,item:card)
                    Button {
                        var b = layout.board
                        if b.expanded.contains(card) { b.expanded.remove(card) } else { b.expanded.insert(card) }
                        board.wrappedValue = b
                    } label: { Image(systemName:layout.board.expanded.contains(card) ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                        .buttonStyle(.borderless).accessibilityLabel("Toggle card size")
                    Button("Hide",systemImage:"eye.slash") {
                        var b = layout.board
                        b.cards.removeAll{$0 == card}; b.expanded.remove(card); board.wrappedValue = b
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(layout.board.cards.count < 2)
                }.frame(minHeight:44)
            }
            Menu("Add card") {
                ForEach(StudioCard.allCases.filter{ !layout.board.cards.contains($0) },id:\.self) { item in
                    Button(item.rawValue) { board.wrappedValue.cards.append(item) }
                }
            }
            if layout.board.cards.contains(.shortcuts) {
                RouteSelection(routes:board.links,limit:12,label:"Dock destinations")
            }
            DisclosureGroup("Friday briefing workflow") {
                Text("Choose local reports to run together on this dashboard. Run manually from Home.").font(.footnote)
                ForEach(layout.board.steps,id:\.self) { step in
                    HStack {
                        Text(step.rawValue)
                        Spacer()
                        StudioMove(items:board.steps,item:step)
                        Button("Remove",systemImage:"minus.circle") { board.wrappedValue.steps.removeAll{$0 == step} }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Menu("Add report") {
                    ForEach(StudioCheck.allCases.filter{ !layout.board.steps.contains($0) },id:\.self) { step in
                        Button(step.rawValue) { board.wrappedValue.steps.append(step) }
                    }
                }.disabled(layout.board.steps.count == StudioCheck.allCases.count)
            }
            TextField("New dashboard name",text:$title)
            Button("Duplicate dashboard") {
                let b = layout.board
                layout.boards.append(StudioBoard(title:title,cards:b.cards,expanded:b.expanded,links:b.links,checks:b.checks))
                layout.selected = layout.boards.count-1; title = ""
            }.disabled(!StudioLayout.validName(title) || layout.boards.count >= 16 || layout.boards.contains{$0.title.lowercased() == title.lowercased()})
            if layout.selected >= 6 {
                Button("Remove custom dashboard",role:.destructive) {
                    let i = layout.selected; layout.selected = 0
                    if layout.boards.indices.contains(i) { layout.boards.remove(at:i) }
                }
            }
        }
    }
}
struct StudioDock:View {
    let routes:[Int]
    var body:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:12) {
                ForEach(routes,id:\.self) { id in
                    if let item = WorkspaceEntry.all.first(where:{$0.id == id}) {
                        NavigationLink { AnyView(item.screen) } label: {
                            Label(item.title,systemImage:item.symbol).padding(.horizontal).frame(minHeight:44).compassCard(18,refract:true)
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(.horizontal,4)
        }.frame(minHeight:48)
    }
}
struct StudioRoute:ViewModifier {
    @Environment(\.studio) private var theme
    let id:Int
    func body(content:Content) -> some View {
        let links = theme.quick.filter{$0 != id}
        content.navigationBarTitleDisplayMode(theme.largeHeader ? .large : .automatic)
            .safeAreaInset(edge:.bottom) {
                if !links.isEmpty { StudioDock(routes:links).padding(.horizontal,8) }
            }
    }
}
struct TaskWeekChart:View {
    @Environment(\.studio) private var theme
    let tasks:[CompassTask]
    @State private var selected:Date?
    private var dates:[Date] {
        let cal = Calendar.current
        return (0..<7).compactMap{cal.date(byAdding:.day,value:$0,to:cal.startOfDay(for:.now))}
    }
    var body:some View {
        let counts = Dictionary(grouping:tasks,by:{Calendar.current.startOfDay(for:$0.dueDate)}).mapValues(\.count)
        VStack(alignment:.leading) {
            Text("Open tasks due · seven days").font(.headline)
            Chart(dates,id:\.self) { day in
                let x = PlottableValue.value("Due",day,unit:.day)
                let y = PlottableValue.value("Tasks",counts[day] ?? 0)
                switch theme.chart {
                case .line: LineMark(x:x,y:y).symbol(.circle)
                case .area: AreaMark(x:x,y:y)
                case .bars: BarMark(x:x,y:y)
                }
            }.chartXSelection(value:$selected).frame(height:152)
            if let selected {
                Text(selected.formatted(date:.abbreviated,time:.omitted)+" · "+String(counts[Calendar.current.startOfDay(for:selected)] ?? 0))
            } else if tasks.isEmpty { Text("No open tasks.") }
        }.padding().compassCard()
    }
}

struct StudioAssistant:View {
    let layout:StudioLayout
    @EnvironmentObject private var owner:LivingFriday
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var destination:WorkspaceEntry?
    private var live:Bool { !reduce && phase == .active && !FridayLivingLayer.conserve }
    @State private var showPresence = false
    private func orb(_ size:CGFloat) -> some View {
        Button { owner.listen() } label: {
            LivingOrb(owner:owner,diameter:size,moving:live,lowPower:!live)
        }.accessibilityLabel("Start or stop listening")
    }
    private func tools(_ routes:[Int]) -> some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack {
                ForEach(routes,id:\.self) { id in
                    if let item = WorkspaceEntry.all.first(where:{$0.id == id}) {
                        Button { destination = item } label: {
                            Label(item.title,systemImage:item.symbol).padding(.horizontal).frame(minHeight:44).compassCard()
                        }
                    }
                }
            }.padding(.horizontal)
        }.fixedSize(horizontal:false,vertical:true)
    }
    var body:some View {
        Group {
            switch layout.face {
            case .standard: EmptyView()
            case .minimal: Divider()
            case .commands: tools([50,15,10,4,66])
            case .custom: tools(layout.tools)
            case .memory: tools([19,44,59])
            case .voice:
                Button { owner.listen() } label: {
                    VStack {
                        HStack(spacing:3) {
                            ForEach(voice.levels.indices,id:\.self) { i in
                                Capsule().frame(width:6,height:4+64*CGFloat(min(1,max(0,voice.levels[i]))))
                            }
                        }.frame(height:70).accessibilityHidden(true)
                        Text(voice.listening ? "Stop listening" : voice.speaking ? "Interrupt Friday" : "Speak to Friday")
                    }
                }
            case .singularity:
                HStack {
                    orb(82)
                    Button { showPresence = true } label: { Image(systemName:"arrow.up.left.and.arrow.down.right") }.accessibilityLabel("Expand Friday")
                        .fullScreenCover(isPresented:$showPresence) { PresenceStage(owner:owner) }
                    if !owner.lastBubble.isEmpty { Text(verbatim:owner.lastBubble).lineLimit(3).privacySensitive() }
                }.padding(.horizontal)
            case .orbit:
                ZStack {
                    orb(54)
                    ForEach(Array(layout.tools.prefix(6).enumerated()),id:\.element) { index,id in
                        if let item = WorkspaceEntry.all.first(where:{$0.id == id}) {
                            let a = 2 * Double.pi * Double(index) / Double(min(layout.tools.count,6))
                            Button { destination = item } label: {
                                Image(systemName:item.symbol).frame(width:44,height:44).background(.thinMaterial,in:Circle())
                            }.accessibilityLabel(item.title).offset(x:108*cos(a),y:58*sin(a))
                        }
                    }
                }.frame(height:162)
            }
        }
        .orbitSheet(item:$destination) { item in
            NavigationStack { AnyView(item.screen).toolbar { Button("Done") { destination = nil } } }
        }
    }
}

struct StudioBriefing:View {
    let steps:[StudioCheck]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @State private var output = [StudioCheck:String]()
    private func area(_ step:StudioCheck) -> FridayRegistry.Area {
        switch step {
        case .tasks:return .tasks
        case .goals:return .goals
        case .focus:return .focus
        case .workflows:return .workflows
        case .navigation:return .navigation
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Label("Friday briefing",systemImage:"list.clipboard").font(.headline)
            ForEach(steps,id:\.self) { entry in
                Text(entry.rawValue).font(.subheadline.bold())
                if let result = output[entry] { Text(verbatim:result).privacySensitive() }
            }
            Button(output.isEmpty ? "Run local reports" : "Refresh reports") {
                guard phase == .active else { return }
                let snapshot = ModelContext(context.container)
                for entry in steps {
                    do { output[entry] = try FridayRegistry.report(area(entry),extra:entry == .navigation,db:snapshot) }
                    catch { output[entry] = "Unable to load this report. Unlock and retry." }
                }
            }.compassAction()
            if !output.isEmpty { Button("Hide results") { output = [:] } }
        }.frame(maxWidth:.infinity,alignment:.leading).padding().compassCard()
            .onChange(of:steps) { _,_ in output = [:] }
            .onChange(of:phase) { _,state in if state != .active { output = [:] } }
            .onDisappear { output = [:] }
    }
}
