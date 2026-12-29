import SwiftUI
import SwiftData

enum Atlas {
    static let panel = Color(white:0.095)
    static let muted = Color(white:0.74)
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
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let progress = total > 0 ? Double(done) / Double(total) : 0
        let stacked = type >= .xLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment:.leading,spacing:18)) : AnyLayout(HStackLayout(spacing:12))
        ZStack {
            GoldTerrain().opacity(contrast == .increased ? 0.15 : 0.55)
            LinearGradient(colors:[.black.opacity(0.3),.clear,.black.opacity(0.62)],startPoint:.top,endPoint:.bottom)
            layout {
                VStack(alignment:.leading,spacing:6) {
                    Text("TODAY").tracking(3).font(.caption2.bold()).foregroundStyle(Atlas.gold)
                    Text(total == 0 ? "Open day" : "\(done) of \(total)")
                        .font(.system(.largeTitle,design:.serif)).contentTransition(reduce || !motion ? .identity : .numericText())
                    Text(total == 0 ? "Plan your first task" : "Tasks complete").font(.subheadline)
                }
                if !stacked { Spacer(minLength:0) }
                ZStack {
                    CompassSweep().frame(width:108,height:108)
                    ForEach(0..<60,id:\.self) { tick in
                        Capsule().fill(Atlas.gold.opacity(tick % 5 == 0 ? 1 : 0.45))
                            .frame(width:1,height:tick % 5 == 0 ? 8 : 3).offset(y:-48)
                            .rotationEffect(.degrees(Double(tick) * 6))
                    }
                    Circle().stroke(.white.opacity(0.13),lineWidth:3).padding(14)
                    Circle().trim(from:0,to:progress).stroke(Atlas.metal,style:StrokeStyle(lineWidth:3,lineCap:.round))
                        .padding(14).rotationEffect(.degrees(-90))
                    Image(systemName:"location.north.fill").font(.system(size:28)).foregroundStyle(Atlas.metal)
                        .rotationEffect(.degrees(progress * 360))
                }.frame(width:108,height:108).background(.black.opacity(0.65),in:Circle())
                    .animation(reduce || !motion ? nil : .easeInOut(duration:0.6),value:done)
                    .accessibilityHidden(true)
            }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(minHeight:176)
        .background(RadialGradient(colors:[.brown.opacity(0.42),.black],center:.topTrailing,startRadius:0,endRadius:330))
        .clipShape(RoundedRectangle(cornerRadius:26))
        .overlay(RoundedRectangle(cornerRadius:26).stroke(Atlas.gold.opacity(contrast == .increased ? 0.8 : 0.34))).fridayLens()
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Today’s planner")
        .accessibilityValue(total == 0 ? "No tasks scheduled" : "\(done) of \(total) tasks complete")
        .accessibilityHint("Opens the planner")
    }
}

struct WorkspaceCard: View {
    let title: String
    let icon: String
    let index: Int
    let pinned: Bool
    @Environment(\.colorSchemeContrast) private var contrast
    private func drawArcs(_ context: inout GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x:size.width * 0.91, y:size.height * 0.70)
        let angle = Double(index) * 32
        let baseRadius = CGFloat(index % 4) * 5 + 16
        let gold = GraphicsContext.Shading.color(Atlas.gold.opacity(0.12))
        for i in 0..<10 {
            var path = Path()
            let radius = baseRadius + CGFloat(i) * 7
            path.addArc(center:center,radius:radius,startAngle:.degrees(angle),
                        endAngle:.degrees(angle + 235),clockwise:false)
            context.stroke(path,with:gold,lineWidth:0.65)
        }
    }

    private var backdrop: some View {
        Canvas { context, size in drawArcs(&context,size) }
            .background(LinearGradient(colors:[Color(white:0.095),Color(white:0.035)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing))
    }

    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Image(systemName:icon).font(.title2).foregroundStyle(Atlas.metal)
                Spacer()
                if pinned { Image(systemName:"pin.fill").foregroundStyle(Atlas.gold) }
                else { Text(String(format:"%02d",index)).font(.caption2.monospacedDigit()).foregroundStyle(Atlas.muted) }
            }
            Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
        }
        .padding(15).frame(maxWidth:.infinity,minHeight:110,alignment:.leading)
        .background { backdrop }
        .clipShape(RoundedRectangle(cornerRadius:19))
        .overlay(RoundedRectangle(cornerRadius:19).stroke(Color.white.opacity(contrast == .increased ? 0.65 : 0.15))).fridayLens()
    }
}

struct WeekRail: View {
    let tasks: [CompassTask]
    @Binding var day: Date?
    @Environment(\.calendar) private var calendar
    @ScaledMetric(relativeTo: .headline) private var dayWidth: CGFloat = 44
    var body: some View {
        ViewThatFits(in:.horizontal) {
            buttons
            ScrollView(.horizontal) { buttons }.scrollIndicators(.visible)
        }
    }
    private var buttons: some View {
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
                        }.padding(.vertical,12).frame(minWidth:max(44,dayWidth),maxWidth:.infinity)
                            .foregroundStyle(selected ? Color.black : Atlas.gold)
                            .background(selected ? Atlas.gold : Atlas.panel,in:Capsule()).fridayLens()
                            .overlay(Capsule().stroke(Atlas.gold.opacity(selected ? 1 : 0.25), lineWidth:selected ? 2 : 1))
                    }.buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date:.long,time:.omitted) + ", \(count) open tasks")
                    .accessibilityHint(selected ? "Clears the day filter" : "Shows tasks for this day")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}
