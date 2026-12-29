import SwiftUI
import SwiftData

struct CompassShowcase: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("compass.motion") private var motion = true
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query private var goals:[CompassGoal]
    @State private var day = Date()
    @State private var seconds = 0
    @State private var running = false
    @State private var visible = false
    @AppStorage("saved.CompassShowcase.swirl") private var swirl = 3.0
    #if !PERSONAL_BUILD
    @StateObject private var health = CompassHealth()
    #endif
    private var active:Bool { running && visible && phase == .active }
    private var schedule:[CompassTask] { tasks.filter { Calendar.current.isDate($0.dueDate,inSameDayAs:day) } }
    var body: some View {
        CompassList("CompassShowcase",["Workspaces", "Timeline", "Biometrics", "Creative studio"]) {
            Section {
                vortex.frame(height:150).accessibilityHidden(true)
                Slider(value:$swirl,in:1...6) { Text("Vortex twist") }
                if running || seconds > 0 {
                    preview
                    ProgressView(value:Double(seconds),total:180)
                    Text("\(seconds) of 180 seconds").font(.caption).monospacedDigit()
                }
                Button(running ? "Pause tour" : seconds == 0 || seconds == 180 ? "Start three-minute tour" : "Resume tour") {
                    if seconds == 180 { seconds = 0 }
                    running.toggle()
                }
            }.listRowBackground(Color.clear)
            Section("Workspaces") {
                NavigationLink("Friday command center") { CommandCenterDesk() }
                NavigationLink("Life projects") { LifeProjectsDesk() }
                NavigationLink("Money and wellness") { VitalityDesk() }
                NavigationLink("Focus and alerts") { NativeAlerts() }
            }.id("Workspaces")
            Section("Timeline") {
                DatePicker("Day",selection:$day,displayedComponents:.date)
                if schedule.isEmpty { Text("No tasks due on this date.") }
                ForEach(schedule) { item in
                    DisclosureGroup {
                        Text(item.isComplete ? "Completed" : "Open")
                        NavigationLink("Manage tasks") { TasksScreen() }
                    } label: {
                        VStack(alignment:.leading) {
                            Text(item.dueDate,style:.time).font(.caption).foregroundStyle(Atlas.accent)
                            Label(item.title,systemImage:item.isComplete ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
                NavigationLink("Compare with calendar") { CombinedPlanner() }
            }.id("Timeline")
            #if !PERSONAL_BUILD
            Section("Biometrics") {
                Button("Request Health access and refresh") {
                    Task { await health.requestAndLoad(groups:[.heart,.weight,.activity,.sleep]) }
                }.disabled(health.loading)
                Text(health.message).font(.caption)
                ForEach(health.readings) { reading in
                    LabeledContent(reading.id,value:reading.value)
                }
            }.id("Biometrics")
            #endif
            Section("Creative studio") {
                NavigationLink("Drafts and scanning") { NativeStudio() }
                NavigationLink("Photos and PDF") { MediaDesk() }
                NavigationLink("Graphics") { CreativeTools() }
                NavigationLink("Word and Excel") { OfficeDesk() }
                NavigationLink("Document library") { DocumentIndex() }
            }.id("Creative studio")
        }
        .pageIdentity("CompassShowcase").navigationTitle("Day in focus")
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id:active) {
            while active && seconds < 180 {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                seconds += 1
                if seconds == 180 { running = false }
            }
        }
    }
    @ViewBuilder private var preview:some View {
        switch seconds / 30 {
        case 0: NavigationLink("\(schedule.count) tasks on your timeline") { FridayDayDesk() }
        case 1: NavigationLink("\(goals.filter { !$0.isComplete }.count) goals in progress") { GoalDesk() }
        case 2: NavigationLink("Review decisions and follow-ups") { CommandCenterDesk() }
        case 3: NavigationLink("Plan a trip or project") { LifeProjectsDesk() }
        case 4: NavigationLink("Explore your daily trends") { TrendsDashboard() }
        case 5: NavigationLink("Create a document") { NativeStudio() }
        default: Text("Tour complete")
        }
    }
    private var vortex:some View {
        let paused = reduce || !motion || !visible || phase != .active
        let twist = swirl
        return TimelineView(.animation(minimumInterval:1.0/24,paused:paused)) { frame in
            let t = paused ? 0 : frame.date.timeIntervalSinceReferenceDate
            Canvas { context,size in
                for i in 0..<180 {
                    let r = Double(i%60)/60
                    let a = r*twist + Double(i/60)*2.094395 + t*0.6
                    let x = size.width*0.5 + cos(a)*r*size.width*0.47
                    let y = size.height*0.5 + sin(a)*r*size.height*0.46
                    let d = 2 + 3*r
                    let dot = Path(ellipseIn:CGRect(x:x-d/2,y:y-d/2,width:d,height:d))
                    context.fill(dot,with:.color(Atlas.accent.opacity(1-0.7*r)))
                }
            }
        }
    }
}
