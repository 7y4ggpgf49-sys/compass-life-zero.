import SwiftUI
import SwiftData

enum Atlas {
    static let gold = Color(red: 0.96, green: 0.79, blue: 0.48)
    static let metal = LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.77), gold, Color(red: 0.71, green: 0.48, blue: 0.19)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct GoldTerrain: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var visible = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @AppStorage("compass.motion") private var motion = true
    var body: some View {
        let moving = visible && !reduce && motion && !lowPower && phase == .active
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moving)) { clock in
            Canvas { ctx, size in
                let t = moving ? clock.date.timeIntervalSinceReferenceDate * 0.44 : 0
                let width = Double(size.width), height = Double(size.height)
                let ink = Gradient(colors: [.brown.opacity(0.25),Atlas.gold,.white,Atlas.gold,.brown.opacity(0.35)])
                let shading = GraphicsContext.Shading.linearGradient(ink,startPoint: .zero,endPoint: CGPoint(x:width,y:height))
                for row in 0..<32 {
                    var path = Path()
                    let z = Double(row) / 31
                    for step in 0...72 {
                        let x = Double(step) / 72
                        let fold = sin(6*x + 2*z + t) * 0.19 + sin(11*x - 4*z - t) * 0.08
                        let ridge = 0.59 + fold + z * 0.36 - x * 0.19
                        let point = CGPoint(x:x * width,y:height * ridge)
                        if step == 0 { path.move(to:point) } else { path.addLine(to:point) }
                    }
                    ctx.opacity = 0.18 + 0.57 * pow(cos(z * 7 + t), 2)
                    ctx.stroke(path,with:shading,lineWidth:row % 8 == 0 ? 1.35 : 0.5)
                }
                for i in 0..<58 {
                    let k = Double(i)
                    let x = (0.5 + 0.49 * cos(k * 15.3 + t * 0.12)) * width
                    let y = (0.46 + 0.43 * sin(k * 7.8 - t * 0.21)) * height
                    ctx.opacity = 0.5 + 0.4 * sin(k + t)
                    let d = i % 5 == 0 ? 2.2 : 1.1
                    ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(Atlas.gold))
                }
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

struct DayCompass: View {
    let done: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let progress = total > 0 ? Double(done) / Double(total) : 0
        ZStack {
            GoldTerrain()
            LinearGradient(colors:[.black.opacity(0.3),.clear,.black.opacity(0.62)],startPoint:.top,endPoint:.bottom)
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Text("TODAY").tracking(3).font(.caption2.bold()).foregroundStyle(Atlas.gold)
                    Text(total == 0 ? "Open day" : "\(done) of \(total)")
                        .font(.system(.largeTitle,design:.serif)).contentTransition(.numericText())
                    Text(total == 0 ? "Plan your first task" : "Tasks complete").font(.subheadline)
                }
                Spacer()
                ZStack {
                    ForEach(0..<60,id:\.self) { tick in
                        Capsule().fill(Atlas.gold.opacity(tick % 5 == 0 ? 1 : 0.45))
                            .frame(width:1,height:tick % 5 == 0 ? 8 : 3).offset(y:-48)
                            .rotationEffect(.degrees(Double(tick) * 6))
                    }
                    Circle().stroke(.white.opacity(0.13),lineWidth:3).padding(14)
                    Circle().trim(from:0,to:progress).stroke(Atlas.metal,style:StrokeStyle(lineWidth:3,lineCap:.round))
                        .padding(14).rotationEffect(.degrees(-90))
                    Image(systemName:"location.north.fill").font(.title).foregroundStyle(Atlas.metal)
                        .rotationEffect(.degrees(progress * 360))
                }.frame(width:108,height:108).background(.black.opacity(0.65),in:Circle())
                    .animation(reduce ? nil : .easeInOut(duration:0.6),value:done)
                    .accessibilityHidden(true)
            }.padding(20)
        }.frame(minHeight:176)
        .background(RadialGradient(colors:[.brown.opacity(0.42),.black],center:.topTrailing,startRadius:0,endRadius:330))
        .clipShape(RoundedRectangle(cornerRadius:26))
        .overlay(RoundedRectangle(cornerRadius:26).stroke(Atlas.gold.opacity(0.34)))
    }
}

struct WorkspaceCard: View {
    let title: String
    let icon: String
    let index: Int
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Image(systemName:icon).font(.title2).foregroundStyle(Atlas.metal)
                Spacer()
                Text(String(format:"%02d",index)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
        }
        .padding(15).frame(maxWidth:.infinity,minHeight:110,alignment:.leading)
        .background {
            Canvas { c,s in
                for i in 0..<10 {
                    let radius = CGFloat(i * 7 + index % 4 * 5 + 16)
                    let mid = CGPoint(x:s.width * 0.91,y:s.height * 0.70)
                    var p = Path()
                    p.addArc(center:mid,radius:radius,startAngle:.degrees(Double(index * 32)),endAngle:.degrees(Double(index * 32 + 235)),clockwise:false)
                    c.stroke(p,with:.color(Atlas.gold.opacity(0.12)),lineWidth:0.65)
                }
            }
            .background(LinearGradient(colors:[Color(white:0.095),Color(white:0.035)],startPoint:.topLeading,endPoint:.bottomTrailing))
        }.clipShape(RoundedRectangle(cornerRadius:19))
        .overlay(RoundedRectangle(cornerRadius:19).stroke(.white.opacity(0.09)))
    }
}

struct WorkspaceGrid: View {
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        ScrollView {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:type.isAccessibilitySize ? 260 : 145),spacing:12)],spacing:12) {
                tile("Life systems","square.grid.2x2",1) { LifeModules() }
                tile("Insights and alerts","chart.bar",2) { WeeklyInsights() }
                tile("Local specialists","person.3",3) { SpecialistDesk() }
                tile("Tools","square.grid.3x3",4) { ToolLibrary() }
                tile("Progress and habits","flag",5) { ProgressDesk() }
                tile("Documents and spreadsheets","tablecells",6) { OfficeDesk() }
                tile("Photos and PDF","photo",7) { MediaDesk() }
                tile("Daily log","chart.bar",8) { DailyBook() }
                tile("Studio","doc.text.viewfinder",9) { NativeStudio() }
                tile("Agents","clock.arrow.circlepath",10) { AgentDesk() }
                tile("Research and free AI","magnifyingglass",11) { ResearchDesk() }
                tile("Mail","envelope",12) { MailDesk() }
                tile("Compose text or email","square.and.pencil",13) { MessageDesk() }
                tile("Import backup","square.and.arrow.down",14) { ArchiveImport() }
                tile("Tasks","checklist",15) { TasksScreen() }
                tile("Goals","scope",16) { GoalsScreen() }
                tile("Calendar","calendar",17) { NativeCalendarScreen() }
                tile("Reminders","bell.badge",18) { NativeReminderScreen() }
                tile("Memory","brain",19) { NativeMemoryScreen() }
                tile("Encrypted sync","lock.shield",20) { NativeVaultSettingsScreen() }
                tile("Finances","chart.line.uptrend.xyaxis",21) { NativeFinanceScreen() }
                #if !PERSONAL_BUILD
                tile("Apple Health","heart.text.square",22) { NativeHealthScreen() }
                tile("Apple Watch","applewatch",23) { NativeWatchScreen() }
                #endif
                tile("Routines","repeat",25) { RoutineDesk() }
                tile("Profile","person.crop.circle",26) { ProfileInterview() }
                tile("Health coach","heart.text.square",27) { HealthCoach() }
                tile("Growth","leaf",28) { GrowthDesk() }
                tile("Projects","folder",29) { ProjectDesk() }
                tile("Milestones","target",30) { GoalDesk() }
                tile("Practice","graduationcap",31) { PracticeDesk() }
                tile("Documents","doc.text.magnifyingglass",32) { DocumentIndex() }
                tile("Monitoring","antenna.radiowaves.left.and.right",33) { ResearchMonitor() }
                tile("Google","link",34) { GoogleDesk() }
            }.padding(16)
            #if PERSONAL_BUILD
            Text("HealthKit, Watch and widgets require the full signed build.").font(.footnote).foregroundStyle(.secondary).padding()
            #endif
        }.background(Color.black).searchable(text:$query,prompt:"Find a workspace")
    }
    @ViewBuilder private func tile<V: View>(_ title:String,_ icon:String,_ index:Int,@ViewBuilder destination: @escaping () -> V) -> some View {
        if query.isEmpty || title.localizedCaseInsensitiveContains(query) {
            NavigationLink(destination:destination) { WorkspaceCard(title:title,icon:icon,index:index) }.buttonStyle(.plain)
        }
    }
}

struct WeekRail: View {
    let tasks: [CompassTask]
    @Binding var day: Date?
    private let calendar = Calendar.current
    var body: some View {
        HStack(spacing:4) {
            ForEach(0..<7,id:\.self) { offset in
                if let date = calendar.date(byAdding:.day,value:offset,to:calendar.startOfDay(for:.now)) {
                    let selected = day.map { calendar.isDate($0,inSameDayAs:date) } ?? false
                    let count = tasks.filter { !$0.isComplete && calendar.isDate($0.dueDate,inSameDayAs:date) }.count
                    Button {
                        day = selected ? nil : date
                    } label: {
                        VStack(spacing:7) {
                            Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption2)
                            Text(date.formatted(.dateTime.day())).font(.headline.monospacedDigit())
                            Capsule().frame(width:CGFloat(min(count,5) * 3 + 3),height:3).opacity(count == 0 ? 0.14 : 1)
                        }.padding(.vertical,12).frame(maxWidth:.infinity)
                            .foregroundStyle(selected ? Color.black : Atlas.gold)
                            .background(selected ? Atlas.gold : .white.opacity(0.055),in:Capsule())
                    }.buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date:.long,time:.omitted) + ", \(count) open tasks")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}
