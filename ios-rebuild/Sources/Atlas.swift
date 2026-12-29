import SwiftUI
import SwiftData

enum Atlas {
    static let panel = Color(uiColor:.tertiarySystemFill)
    static let muted = Color.secondary
    static let accent = Color(uiColor:.systemBlue)
    static let metal = LinearGradient(colors:[.cyan,accent,.indigo], startPoint:.topLeading,endPoint:.bottomTrailing)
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
            layout {
                VStack(alignment:.leading,spacing:6) {
                    Text("TODAY").tracking(3).font(.caption2.bold()).foregroundStyle(Atlas.accent)
                    Text(total == 0 ? "Open day" : "\(done) of \(total)")
                        .font(.system(.largeTitle,design:.default)).contentTransition(reduce || !motion ? .identity : .numericText())
                    Text(total == 0 ? "Plan your first task" : "Tasks complete").font(.subheadline)
                }
                if !stacked { Spacer(minLength:0) }
                ZStack {
                    CompassSweep().frame(width:108,height:108)
                    ForEach(0..<60,id:\.self) { tick in
                        Capsule().fill(Atlas.accent.opacity(tick % 5 == 0 ? 1 : 0.45))
                            .frame(width:1,height:tick % 5 == 0 ? 8 : 3).offset(y:-48)
                            .rotationEffect(.degrees(Double(tick) * 6))
                    }
                    Circle().stroke(Color.primary.opacity(0.13),lineWidth:3).padding(14)
                    Circle().trim(from:0,to:progress).stroke(Atlas.metal,style:StrokeStyle(lineWidth:3,lineCap:.round))
                        .padding(14).rotationEffect(.degrees(-90))
                    Image(systemName:"location.north.fill").font(.system(size:28)).foregroundStyle(Atlas.metal)
                        .rotationEffect(.degrees(progress * 360))
                }.frame(width:108,height:108).background(Atlas.panel,in:Circle())
                    .animation(reduce || !motion ? nil : .easeInOut(duration:0.6),value:done)
                    .accessibilityHidden(true)
            }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(minHeight:176)
        .compassCard(26,refract:true).fridayLens()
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
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            HStack {
                Image(systemName:icon).font(.title2).foregroundStyle(Atlas.metal)
                Spacer()
                if pinned { Image(systemName:"pin.fill").foregroundStyle(Atlas.accent) }
                else { Text(String(format:"%02d",index)).font(.caption2.monospacedDigit()).foregroundStyle(Atlas.muted) }
            }
            Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
        }
        .padding(15).frame(maxWidth:.infinity,minHeight:110,alignment:.leading)
        .compassCard(19,refract:true).fridayLens()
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
                            .foregroundStyle(selected ? Color.white : Atlas.accent)
                            .background(selected ? Atlas.accent : Atlas.panel,in:Capsule()).fridayLens()
                            .overlay(Capsule().stroke(Atlas.accent.opacity(selected ? 1 : 0.25), lineWidth:selected ? 2 : 1))
                    }.buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date:.long,time:.omitted) + ", \(count) open tasks")
                    .accessibilityHint(selected ? "Clears the day filter" : "Shows tasks for this day")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}
