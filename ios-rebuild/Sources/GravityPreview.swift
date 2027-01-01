import SwiftUI
import SwiftData
import Charts
import EventKit

struct GravityPreview:View {
    @ObservedObject var owner:LivingFriday
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("singularity.diameter") private var size = 48.0
    var body:some View {
        LivingOrb(owner:owner,diameter:min(154,max(80,size*2)),moving:motion,lowPower:FridayLivingLayer.conserve,stage:true)
            .frame(maxWidth:.infinity).background(.ultraThinMaterial)
    }
}

private struct EnergyPicker:View {
    let energy:FridayEnergy
    @AppStorage private var rgb:Int
    init(_ energy:FridayEnergy) {
        self.energy = energy
        _rgb = AppStorage(wrappedValue:energy.rgb,energy.key)
    }
    var body:some View {
        ColorPicker(energy.rawValue.capitalized,selection:Binding(get:{energy.color(rgb)},set:{ value in
            var r:CGFloat = 0,g:CGFloat = 0,b:CGFloat = 0,a:CGFloat = 1
            guard UIColor(value).getRed(&r,green:&g,blue:&b,alpha:&a) else { return }
            func byte(_ x:CGFloat) -> Int { Int((min(1,max(0,x))*255).rounded()) }
            rgb = byte(r)*65536+byte(g)*256+byte(b)
        }),supportsOpacity:false)
    }
}

struct PresenceControls:View {
    @EnvironmentObject private var owner:LivingFriday
    @AppStorage("presence.form") private var form = FridayForm.miniature.rawValue
    @AppStorage("presence.automatic") private var automatic = true
    @AppStorage("presence.still") private var still = false
    @AppStorage("presence.detail") private var detail = 2
    @AppStorage("presence.opacity") private var opacity = 1.0
    @AppStorage("presence.gesture") private var gesture = 0.85
    @AppStorage("presence.expression") private var expression = 0.85
    @AppStorage("presence.turbulence") private var turbulence = 0.7
    @AppStorage("presence.point") private var point = 1.0
    @AppStorage("presence.quality") private var quality = 1
    @AppStorage("presence.panel") private var panel = true
    @AppStorage("presence.preset") private var preset = Data()
    @AppStorage("presence.previous") private var previous = Data()
    @State private var enlarged = false
    @State private var feedback = ""
    private var keys:[String] {
        CinemaLook.keys + ["presence.form","presence.automatic","presence.still","presence.detail","presence.opacity","presence.gesture",
         "presence.expression","presence.turbulence","presence.point","presence.quality","presence.panel",
         "gravity.audio","gravity.travel","gravity.disk","gravity.density","gravity.distort","gravity.strength",
         "gravity.voiceGain","gravity.bubbleSpeed","singularity.diameter","singularity.roam"]
         + FridayEnergy.allCases.map(\.key) + SingularityMood.allCases.map { "gravity.state."+$0.rawValue }
    }
    private func snapshot() throws -> Data {
        let list = UserDefaults.standard.dictionaryRepresentation().filter { keys.contains($0.key) }
        return try PropertyListSerialization.data(fromPropertyList:list,format:.binary,options:0)
    }
    private func restore(_ data:Data?) {
        do {
            var list:[String:Any] = [:]
            if let data {
                guard let saved = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
                      saved.keys.allSatisfy(keys.contains) else { throw CocoaError(.fileReadCorruptFile) }
                list = saved
            }
            previous = try snapshot()
            for key in keys { UserDefaults.standard.set(list[key],forKey:key) }
            feedback = "Appearance restored. Undo is available."
        } catch { feedback = "Unable to restore this appearance." }
    }
    private func slider(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double> = 0...1) -> some View {
        VStack {
            LabeledContent(title,value:value.wrappedValue.formatted(.percent))
            Slider(value:value,in:range,step:0.05).accessibilityLabel(title)
        }
    }
    var body:some View {
        Group {
            Toggle("Adapt to space and activity",isOn:$automatic)
            Picker("Presence",selection:$form) {
                ForEach(FridayForm.allCases,id:\.rawValue) { Text($0.rawValue).tag($0.rawValue) }
            }.disabled(automatic)
            Text("Friday currently uses energy forms. Lock a form by turning off adaptation. Fullscreen stays compact over other workspaces.").font(.caption)
            Button("Open fullscreen presence") { enlarged = true }
                .fullScreenCover(isPresented:$enlarged) { PresenceStage(owner:owner) }
            Picker("Energy detail",selection:$detail) {
                Text("Abstract").tag(0); Text("Stylized").tag(1); Text("Hologram").tag(2)
            }
            Picker("Rendering",selection:$quality) { Text("Economy").tag(0); Text("Adaptive").tag(1) }
            Toggle("Still presence",isOn:$still)
            Toggle("Stronger dialogue background",isOn:$panel)
            DisclosureGroup("Expression and particles") {
                slider("Opacity",$opacity,0.4...1)
                slider("Motion intensity",$gesture)
                slider("Voice response",$expression)
                slider("Particle size",$point,0.5...2)
                slider("Turbulence",$turbulence)
            }
            DisclosureGroup("Energy colors") {
                ForEach(FridayEnergy.allCases,id:\.rawValue) { EnergyPicker($0) }
            }
            DisclosureGroup("Save and restore") {
                Button("Save current look") {
                    do { preset = try snapshot(); feedback = "Look saved on this device." }
                    catch { feedback = "Could not save this look." }
                }
                Button("Apply saved look") { restore(preset) }.disabled(preset.isEmpty)
                Button("Restore defaults") { restore(nil) }
                Button("Undo last restore") { restore(previous) }.disabled(previous.isEmpty)
                Text(feedback).font(.caption)
            }
        }
    }
}

struct PresenceStage:View {
    @AppStorage("singularity.roam") private var rotate = true
    @AppStorage("gravity.travel") private var sensitivity = 1.0
    private func rotation(_ width:CGFloat) -> Double {
        Double(width) * min(2,max(0.5,sensitivity)) / 150
    }
    @ObservedObject var owner:LivingFriday
    @Environment(\.dismiss) private var dismiss
    @AppStorage("compass.motion") private var motion = true
    @State private var section = "Conversation"
    @State private var yaw = 0.0
    @GestureState private var turn = 0.0
    private func bounded(_ value:Double) -> Double { min(1.2,max(-1.2,value)) }
    @State private var focus = CGRect.zero
    @State private var frame = CGRect.zero
    private var reply:String {
        owner.cinematic ? owner.stageReply : owner.lastBubble
    }
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var direction:CGPoint? {
        guard section != "Conversation",!focus.isEmpty,!frame.isEmpty else { return nil }
        return CGPoint(x:focus.midX-frame.midX,y:focus.midY-frame.midY)
    }
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityVoiceOverEnabled) private var reader
    @AppStorage("presence.still") private var still = false
    @AppStorage("gravity.distort") private var ambient = true
    @AppStorage("gravity.strength") private var intensity = 0.8
    @AppStorage("singularity.sleep") private var sleeping = false
    private let gold = Color(red:1,green:0.82,blue:0.48)
    private var canAnimate:Bool { motion && !reduce && !reader && !still && !FridayLivingLayer.conserve }
    private var transcribing:Bool { voice.listening && !voice.partial.isEmpty }
    private var hasPanel:Bool { section != "Conversation" || transcribing || !reply.isEmpty }

    private func projection(_ side:CGFloat) -> some View {
        LivingOrb(owner:owner,diameter:side,moving:motion && !reduce,
                  lowPower:FridayLivingLayer.conserve,stage:true,pointing:direction,yaw:bounded(yaw+turn))
            .overlay {
                if rotate && !reader {
                    Color.clear.contentShape(Circle())
                        .gesture(DragGesture(minimumDistance:12)
                            .updating($turn) { drag,state,_ in state = rotation(drag.translation.width) }
                            .onEnded { yaw = bounded(yaw+rotation($0.translation.width)) })
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("friday.projection")
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame = $0 }
    }

    @ViewBuilder private var readingPane:some View {
        if section != "Conversation" {
            ProjectionBriefing(section:section).id(section)
        } else {
            ScrollView {
                VStack(alignment:.leading,spacing:10) {
                    if transcribing {
                        Label("Listening",systemImage:"mic").font(.headline)
                        Text(verbatim:voice.partial)
                    } else {
                        HStack {
                            Text("Friday").font(.headline)
                            Spacer()
                            ShareLink(item:reply).labelStyle(.iconOnly)
                                .frame(minWidth:44,minHeight:44).accessibilityLabel("Share Friday’s reply")
                        }
                        Text(verbatim:reply).textSelection(.enabled)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }

    private func stage(_ size:CGSize) -> some View {
        let dimensions = FridayStageFraming(size:size,panel:hasPanel,presentation:section != "Conversation",
                                              largeText:type.isAccessibilitySize)
        let layout = dimensions.sideways ? AnyLayout(HStackLayout(spacing:dimensions.gap))
                                         : AnyLayout(VStackLayout(spacing:dimensions.gap))
        return layout {
            projection(dimensions.diameter)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
            if hasPanel {
                readingPane
                    .padding(12)
                    .frame(width:dimensions.panelWidth,height:dimensions.panelHeight)
                    .background(opaque ? AnyShapeStyle(Color(white:0.12)) : AnyShapeStyle(.regularMaterial),
                                in:RoundedRectangle(cornerRadius:22,style:.continuous))
                    .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { focus = $0 }
                    .privacySensitive()
            }
        }.frame(width:size.width,height:size.height)
    }

    private var controls:some View {
        HStack(spacing:14) {
            if voice.speaking || voice.listening || owner.inConversation {
                Button {
                    owner.voiceStop = UUID()
                    voice.stop()
                } label: {
                    Image(systemName:"stop.fill").frame(width:48,height:48)
                        .background(.regularMaterial,in:Circle())
                }
                .accessibilityLabel(voice.speaking ? "Stop speaking" : (voice.listening ? "Stop listening" : "Stop voice session"))
                .accessibilityIdentifier("friday.stage.stop")
            } else if owner.cinematic && !sleeping {
                Button { owner.listen() } label: {
                    Image(systemName:"mic.fill").frame(width:48,height:48)
                        .background(.regularMaterial,in:Circle())
                }
                .disabled(owner.busy || owner.reviewMessage != nil || owner.interviewActive)
                .accessibilityLabel("Speak to Friday").accessibilityIdentifier("friday.stage.listen")
            }
            Button { dismiss();owner.compose() } label: {
                ViewThatFits(in:.horizontal) {
                    Label("Return and reply",systemImage:"arrowshape.turn.up.left").fixedSize()
                    Text("Reply").fixedSize()
                    Image(systemName:"arrowshape.turn.up.left")
                }
                .font(.headline).foregroundStyle(.black)
                .padding(.horizontal,20).frame(minWidth:48,minHeight:48)
                .background(gold,in:Capsule())
            }
            .accessibilityLabel("Return and reply").accessibilityIdentifier("friday.stage.reply")
            .disabled(owner.busy && !owner.inConversation)
        }.buttonStyle(.plain)
    }

    var body:some View {
        NavigationStack {
            VStack(spacing:12) {
                GeometryReader { geo in stage(geo.size) }
                controls
            }
            .padding(.horizontal,16).padding(.bottom,10)
            .background {
                Color.black.ignoresSafeArea()
                if ambient && !opaque && !FridayLivingLayer.conserve {
                    let energy = FridayEnergy.forMood(owner.presentation(voice))
                    RadialGradient(colors:[energy.color(energy.rgb).opacity(0.14*min(1,max(0,intensity))),.clear],
                                   center:.center,startRadius:0,endRadius:340)
                        .animation(canAnimate ? .easeInOut(duration:0.35) : nil,value:energy)
                        .ignoresSafeArea().allowsHitTesting(false)
                }
            }
            .navigationTitle("Friday")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden,for:.navigationBar)
            .toolbar {
                ToolbarItem(placement:.topBarLeading) {
                    Menu("Present",systemImage:"chart.xyaxis.line") {
                        Menu("View angle") {
                            Button("Turn left") { yaw = bounded(yaw-0.3) }
                            Button("Face forward") { yaw = 0 }
                            Button("Turn right") { yaw = bounded(yaw+0.3) }
                        }
                        Picker("Local presentation",selection:$section) {
                            ForEach(["Conversation","Today","Priorities","Goals","Research","Missions"],id:\.self) { Text($0) }
                            ForEach(LifePulse.Measure.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }
                    }.accessibilityIdentifier("friday.presentation")
                }
                ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("friday.stage.done") }
            }
        }.preferredColorScheme(.dark).tint(gold)
    }
}

/// The user chooses one local source per presentation. No generated claims,
/// off-device requests or inferred authorization from a transcript.
private struct ProjectionBriefing:View {
    let section:String
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @State private var trend:LifePulse.Trend?
    @State private var chosen:Date?
    @State private var message = ""
    @State private var error = false
    @State private var refresh = 0
    @State private var days = 7
    @State private var ready = false
    @StateObject private var calendar = CompassCalendar()
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Text(section).font(.headline)
                    Spacer()
                    Button("Refresh",systemImage:"arrow.clockwise") { refresh += 1 }
                        .labelStyle(.iconOnly)
                }
                if phase != .active {
                    Text("Paused")
                } else if section == "Missions" {
                    ProjectionMissions()
                } else if !ready {
                    ProgressView("Reading local records")
                } else if error {
                    Text(message)
                    Button("Retry") { refresh += 1 }
                } else if let metric = LifePulse.Measure(rawValue:section) {
                    Picker("Complete days",selection:$days) {
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                    }.pickerStyle(.segmented)
                    if let trend {
                        Text(trend.description).textSelection(.enabled).accessibilityIdentifier("presentation.value")
                        if !trend.daily.isEmpty {
                            Chart(trend.daily.keys.sorted(),id:\.self) { date in
                                if let amount = trend.daily[date] {
                                    BarMark(x:.value("Day",date,unit:.day),y:.value(metric.rawValue,amount/(metric.money ? 100 : 1)))
                                        .foregroundStyle(chosen.map { Calendar.current.isDate($0,inSameDayAs:date) } == true ? Color.orange : Color.accentColor)
                                }
                            }.frame(height:108).chartXSelection(value:$chosen)
                            if let chosen {
                                let value = trend.daily[Calendar.current.startOfDay(for:chosen)]
                                Text(chosen.formatted(date:.abbreviated,time:.omitted)+" · "+(value.map(metric.format) ?? "No record"))
                            }
                        }
                        Text("\(trend.recordedDays) of \(days) complete days recorded through yesterday. Missing days are unknown.").font(.caption)
                    } else { Text("No records in either comparison period.") }
                    NavigationLink("Inspect entries") { DailyBook(category:metric.rawValue) }
                } else {
                    Text(verbatim:message).textSelection(.enabled)
                    if section == "Goals" { NavigationLink("Inspect milestones") { GoalDesk() } }
                    if section == "Priorities" { NavigationLink("Explore dependencies") { LifePulseDesk() } }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { note in
            if let source = note.object as? ModelContext,source.container === db.container { refresh += 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in refresh += 1 }
        .task(id:"\(days)-\(refresh)-\(phase == .active)") {
            guard phase == .active,section != "Missions" else { return }
            ready = false;error = false;chosen = nil;trend = nil
            do {
                try await Task.sleep(for:.milliseconds(120))
                let context = ModelContext(db.container)
                if let kind = LifePulse.Measure(rawValue:section) {
                    trend = try LifePulse.review(context,days:days,only:[kind]).first
                } else if section == "Today" {
                    guard EKEventStore.authorizationStatus(for:.event) == .fullAccess,
                          let interval = Calendar.current.dateInterval(of:.day,for:Date()) else {
                        message = "Full Apple Calendar access is needed. Connect in Calendar and refresh."
                        ready = true;return
                    }
                    let events = try await calendar.events(in:interval)
                    try Task.checkCancellation()
                    let rows = events.compactMap { item -> String? in
                        guard let date = item.startDate else { return nil }
                        return (item.isAllDay ? "All day" : date.formatted(date:.omitted,time:.shortened))+" · "+(item.title ?? "Untitled")
                    }
                    message = rows.isEmpty ? "No calendar events today." : rows.joined(separator:"\n")
                } else if section == "Priorities" {
                    message = try LifePulse.priorities(context).summary
                } else {
                    message = try FridayRegistry.report(section == "Research" ? .research : .goals,extra:section == "Research",db:context)
                }
            } catch is CancellationError { return }
            catch { self.error = true;message = "Could not load this source. Check access and retry." }
            ready = true
        }
    }
}

private struct ProjectionMissions:View {
    @ObservedObject private var engine = MissionEngine.shared
    var body:some View {
        if engine.book.jobs.isEmpty { Text("No stored missions.") }
        ForEach(engine.book.jobs.prefix(8)) { job in
            DisclosureGroup {
                Text(verbatim:job.report).textSelection(.enabled)
            } label: { CrewRow(job:job) }
        }
        NavigationLink("Open Mission Control") { AgentDesk() }
    }
}
