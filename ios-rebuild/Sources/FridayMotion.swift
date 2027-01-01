import SwiftUI
import SwiftData
import Charts

// Keep the timeline local so clock ticks never refetch or rebuild the dashboard.
struct FridayWave:View {
    var live = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @AppStorage("compass.motion") private var motion = true
    var body: some View {
        let running = motion && !reduce && phase == .active
        TimelineView(.animation(minimumInterval:1.0 / 24,paused:!running)) { time in
            let speed:Double = live ? 7 : 3
            let t:Double = running ? time.date.timeIntervalSinceReferenceDate * speed : 0.7
            Canvas { context,size in
                Self.drawBars(&context,size:size,time:t)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private static func drawBars(_ context:inout GraphicsContext,size:CGSize,time:Double) {
        let width:CGFloat = size.width / 13
        for i in 0..<13 {
            let index = Double(i)
            let envelope = sin((index + 1) * Double.pi / 14)
            let fraction = 0.12 + envelope * (0.49 + 0.36 * sin(time - index * 0.83))
            let height = size.height * CGFloat(fraction)
            let rect = CGRect(x:width * CGFloat(i),y:(size.height-height)/2,width:width*0.65,height:height)
            let color = Color(red:0.96,green:0.79,blue:0.48).opacity(0.5 + 0.5 * envelope)
            context.fill(Path(roundedRect:rect,cornerRadius:width),with:.color(color))
        }
    }
}

struct CompassSweep:View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @AppStorage("compass.motion") private var motion = true
    var body: some View {
        if motion && !reduce && phase == .active {
            TimelineView(.animation(minimumInterval:1.0/24)) { clock in
                let angle = clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:6) * 60
                ZStack {
                    Circle().trim(from:0,to:0.31)
                        .stroke(AngularGradient(colors:[.clear,Atlas.accent],center:.center,startAngle:.zero,endAngle:.degrees(112)),lineWidth:2)
                    Circle().fill(.white).frame(width:5,height:5).offset(x:54)
                        .shadow(color:Atlas.accent,radius:4).rotationEffect(.degrees(111.6))
                }.rotationEffect(.degrees(angle))
            }.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct WorkloadDesk:View {
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("workload.days") private var length = 7
    @AppStorage("workload.filter") private var mode = 0
    @State private var selection:Int?
    @State private var appeared = false
    @State private var now = Date()
    @Environment(\.scenePhase) private var phase
    private struct Bucket:Identifiable {
        let id:Int
        let day:Date
        let items:[CompassTask]
    }
    private var series:[Bucket] {
        let start = calendar.startOfDay(for:now)
        let filtered = tasks.filter { mode == 0 ? !$0.isComplete : (mode == 1 ? $0.isComplete : true) }
        let groups = Dictionary(grouping:filtered) { calendar.startOfDay(for:$0.dueDate) }
        return (0..<length).compactMap { i in
            guard let date = calendar.date(byAdding:.day,value:i-length/2,to:start) else { return nil }
            return Bucket(id:i,day:date,items:groups[date] ?? [])
        }
    }
    var body:some View {
        let data = series
        let selected = data.first { $0.id == (selection ?? length/2) }
        let overdue = tasks.filter { !$0.isComplete && $0.dueDate < now }
        CompassList {
            Section("Tasks by due date") {
                Picker("Date window",selection:$length) {
                    ForEach([7,15,31],id:\.self) { Text("\($0) days").tag($0) }
                }.pickerStyle(.segmented).onChange(of:length) { _,_ in selection = nil }
                Picker("Show",selection:$mode) {
                    Text("Open").tag(0)
                    Text("Done").tag(1)
                    Text("All").tag(2)
                }.pickerStyle(.segmented)
                Chart(data) { day in
                    BarMark(x:.value("Day",day.id),y:.value("Tasks",appeared ? day.items.count : 0))
                        .foregroundStyle(day.id == selected?.id ? Color.white : Atlas.accent)
                        .cornerRadius(4)
                        .accessibilityLabel(day.day.formatted(date:.abbreviated,time:.omitted))
                        .accessibilityValue("\(day.items.count) tasks")
                }
                .chartXAxis {
                    AxisMarks(values:[0,length/2,length-1]) { tick in
                        AxisValueLabel {
                            if let id = tick.as(Int.self),let point = data.first(where:{$0.id == id}) {
                                Text(point.day,format:.dateTime.month().day())
                            }
                        }
                    }
                }
                .chartXSelection(value:$selection)
                .frame(height:180)
                .animation(motion && !reduce ? .easeOut(duration:0.6) : nil,value:appeared)
                .animation(motion && !reduce ? .easeInOut(duration:0.3) : nil,value:mode)
                .onAppear { appeared = true }
                Picker("Inspect day",selection:Binding(get:{selection ?? length/2},set:{selection = $0})) {
                    ForEach(data) { point in Text(point.day,format:.dateTime.weekday().month().day()).tag(point.id) }
                }
                if let peak = data.max(by:{$0.items.count < $1.items.count}), !peak.items.isEmpty {
                    LabeledContent("Busiest date",value:"\(peak.day.formatted(.dateTime.month().day())) · \(peak.items.count)")
                }
            }
            if let selected {
                Section("\(selected.items.count) due on \(selected.day.formatted(date:.abbreviated,time:.omitted))") {
                    ForEach(selected.items) { task in
                        Label(task.title,systemImage:task.isComplete ? "checkmark.circle.fill" : "circle")
                    }
                }
            }
            Section("\(overdue.count) overdue across all dates") {
                ForEach(overdue.prefix(10)) { task in
                    LabeledContent(task.title,value:task.dueDate.formatted(date:.abbreviated,time:.shortened))
                }
                NavigationLink("Manage tasks") { TasksScreen() }
                NavigationLink("Money and wellness charts") { TrendsDashboard() }
            }
        }
        .pageIdentity("WorkloadDesk").navigationTitle("Workload")
        .task(id:phase) {
            while phase == .active && !Task.isCancelled {
                now = .now
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
            }
        }
    }
}

struct BillOutlook:View {
    @Query(sort:\CompassBill.due) private var bills:[CompassBill]
    @AppStorage("outlook.days") private var days = 30
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var selected:String?
    @State private var expanded = false
    private struct Total:Identifiable {
        let id:String
        let cents:Decimal
    }
    private func dollars(_ cents:Decimal) -> String { (cents/100).formatted(.currency(code:"USD")) }
    var body:some View {
        TimelineView(.periodic(from:.now,by:60)) { time in
            outlook(at:time.date)
        }.pageIdentity("BillOutlook").navigationTitle("Bill outlook")
    }
    private func summarize(_ bills:[CompassBill]) -> [Total] {
        var sums:[String:Decimal] = [:]
        for bill in bills { sums[bill.category,default:Decimal.zero] += Decimal(bill.cents) }
        var groups = [Total]()
        for (category,cents) in sums { groups.append(Total(id:category,cents:cents)) }
        groups.sort { left,right in
            if left.cents == right.cents { return left.id < right.id }
            return left.cents > right.cents
        }
        return groups
    }
    private func chart(_ totals:[Total]) -> some View {
        Chart(totals) { total in
            BarMark(x:.value("USD",expanded ? NSDecimalNumber(decimal:total.cents).doubleValue/100 : 0.0),
                    y:.value("Category",total.id))
            .foregroundStyle(selected == total.id ? Color.white : Atlas.accent)
            .accessibilityLabel(total.id).accessibilityValue(dollars(total.cents))
        }
        .frame(height:CGFloat(max(120,totals.count*36)))
        .chartYSelection(value:$selected)
        .animation(motion && !reduce ? .easeOut(duration:0.55) : nil,value:expanded)
        .onAppear { expanded = true }
    }
    private func outlook(at date:Date) -> some View {
            let today = Calendar.current.startOfDay(for:date)
            let limit = Calendar.current.date(byAdding:.day,value:days,to:today) ?? today
            let due = bills.filter { !$0.paid && $0.due < limit }
            let totals = summarize(due)
            return CompassList {
                Picker("Through",selection:$days) {
                    ForEach([7,14,30,90],id:\.self) { Text("\($0)d").tag($0) }
                }.pickerStyle(.segmented).onChange(of:days) { _,_ in selected = nil }
                Section("Unpaid, including overdue") {
                    Text(dollars(totals.reduce(Decimal.zero) { $0 + $1.cents }))
                        .font(.largeTitle.bold()).foregroundStyle(Atlas.accent)
                    Text("Counts each recorded bill once. Future repeats appear when their next bill is created.").font(.footnote)
                    if totals.isEmpty { Text("No unpaid bills for this period.") }
                    else {
                        chart(totals)
                        ForEach(totals) { total in
                            Button {
                                selected = selected == total.id ? nil : total.id
                            } label: {
                                LabeledContent(total.id,value:dollars(total.cents))
                            }.accessibilityAddTraits(selected == total.id ? .isSelected : [])
                        }
                    }
                }
                Section(selected ?? "All categories") {
                    if selected != nil { Button("Clear filter") { selected = nil } }
                    ForEach(due.filter { selected == nil || $0.category == selected }) { bill in
                        VStack(alignment:.leading) {
                            LabeledContent(bill.title,value:dollars(Decimal(bill.cents)))
                            Text((bill.due < today ? "Overdue • " : "Due • ")+bill.due.formatted(date:.abbreviated,time:.omitted)).font(.caption)
                        }
                    }

                }
            }
    }
}
