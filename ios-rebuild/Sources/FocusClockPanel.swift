import SwiftUI
import Charts

@MainActor struct FocusTimerPanel: View {
    @ObservedObject private var clock = FocusClock.shared
    @AppStorage("compass.focus.minutes") private var minutes = 25
    @AppStorage("compass.focus.pomodoro") private var pomodoro = true
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var end = false
    @State private var error = ""
    @State private var busy = false
    #if !PERSONAL_BUILD
    @AppStorage("compass.focus.live") private var live = false
    #endif

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("Focus timer",systemImage:"scope").font(.headline)
                Spacer()
                NavigationLink { FocusClockStats() } label: {
                    Label("Stats",systemImage:"chart.bar.fill").font(.subheadline.bold())
                }
            }
            if let session = clock.model.session {
                TimelineView(.periodic(from:.now,by:1)) { tick in
                    active(session,now:tick.date)
                }
            } else {
                settings
            }
            if !error.isEmpty || !clock.message.isEmpty {
                Text(verbatim:error.isEmpty ? clock.message : error).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Atlas.accent.opacity(0.065),in:RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(Atlas.accent.opacity(0.23)))
        .tint(Atlas.accent)
        .disabled(busy)
        .confirmationDialog("End this timer? Only completed focus rounds count.",isPresented:$end,titleVisibility:.visible) {
            Button("End timer",role:.destructive) { perform { await clock.stop() } }
        }
    }

    private var settings: some View {
        VStack(alignment:.leading,spacing:12) {
            Picker("Routine",selection:$pomodoro) {
                Text("Single").tag(false)
                Text("Pomodoro").tag(true)
            }.pickerStyle(.segmented)
            Stepper("\(minutes) min per round",value:$minutes,in:1...180)
            if pomodoro {
                Text("4 rounds with three 5-minute breaks • \(minutes*4+15) min total")
                    .font(.caption).foregroundStyle(.secondary)
            }
            #if !PERSONAL_BUILD
            Toggle("Lock Screen countdown",isOn:$live).font(.subheadline)
            if live { Text("Counts down the entire routine. Live Activities support up to eight hours and require permission.").font(.caption) }
            #endif
            Button {
                perform { try await clock.start(minutes:minutes,pomodoro:pomodoro) }
            } label: {
                Label("Start focus",systemImage:"play.fill").font(.headline)
                    .frame(maxWidth:.infinity,minHeight:44)
            }.compassAction()
        }
    }

    private func active(_ s:FocusClockModel.Session,now:Date) -> some View {
        let left = Int(ceil(s.remaining(now)))
        let progress = 1 - s.remaining(now)/s.duration
        let tint = s.isBreak ? Color.mint : Atlas.accent
        let paused = s.pausedSeconds != nil
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing:16)) : AnyLayout(HStackLayout(spacing:20))
        return layout {
            ZStack {
                Circle().stroke(tint.opacity(0.15),lineWidth:8)
                Circle().trim(from:0,to:CGFloat(progress))
                    .stroke(tint,style:StrokeStyle(lineWidth:8,lineCap:.round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduce || !motion || paused ? nil : .linear(duration:0.85),value:progress)
                    .id(s.phase)
                VStack(spacing:4) {
                    Image(systemName:paused ? "pause.fill" : s.isBreak ? "cup.and.saucer.fill" : "scope")
                        .font(.subheadline).foregroundStyle(tint)
                    Text(String(format:"%02d:%02d",left/60,left%60))
                        .font(.system(size:25,weight:.semibold,design:.rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(width:120,height:120)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(paused ? "Paused" : "Remaining time")
            .accessibilityValue("\(left/60) minutes, \(left%60) seconds")
            VStack(alignment:.leading,spacing:8) {
                Text(s.label).font(.headline).fridayLens(.focus)
                if paused { Text("Paused").font(.caption) }
                else { Text("Ends \(s.end.formatted(date:.omitted,time:.shortened))").font(.caption) }
                if s.pomodoro {
                    HStack(spacing:5) {
                        ForEach(0..<4,id:\.self) { i in
                            Capsule().fill(i*2 <= s.phase ? tint : tint.opacity(0.2)).frame(height:5)
                        }
                    }.accessibilityHidden(true)
                }
                HStack {
                    Button { perform { await clock.togglePause() } } label: {
                        Image(systemName:paused ? "play.fill" : "pause.fill").frame(minWidth:30,minHeight:32)
                    }.accessibilityLabel(paused ? "Resume" : "Pause")
                    Button { end = true } label: {
                        Image(systemName:"stop.fill").frame(minWidth:30,minHeight:32)
                    }.accessibilityLabel("End timer")
                }.buttonStyle(.bordered)
            }
        }
    }

    private func perform(_ action:@escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = ""
        Task {
            defer { busy = false }
            do { try await action() }
            catch { self.error = error.localizedDescription }
        }
    }
}

@MainActor private struct FocusClockStats: View {
    @ObservedObject private var clock = FocusClock.shared
    @State private var clear = false
    private struct Day: Identifiable {
        let id: Date
        let minutes:Int
    }
    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for:.now)
        let totals = clock.model.totals(on:today)
        let days = (-6...0).compactMap { cal.date(byAdding:.day,value:$0,to:today) }.map {
            Day(id:$0,minutes:clock.model.totals(on:$0).minutes)
        }
        CompassList("FocusClockStats",["Today", "Recent rounds"]) {
            VStack(alignment:.leading,spacing:10) {
                Label("Focus time today",systemImage:"timer").font(.headline)
                Text("\(totals.minutes/60) h \(totals.minutes%60) min").font(.largeTitle.monospacedDigit())
                if totals.rounds > 0 {
                    HStack {
                        ForEach(0..<min(totals.rounds,16),id:\.self) { _ in
                            Capsule().fill(.teal).frame(maxWidth:14,minHeight:22,maxHeight:22)
                        }
                        if totals.rounds > 16 { Text("+\(totals.rounds-16)") }
                    }.accessibilityLabel("\(totals.rounds) rounds completed")
                }
            }.padding().compassCard()
            Section("Today") {
                LabeledContent("Focused",value:"\(totals.minutes) min")
                LabeledContent("Completed rounds",value:String(totals.rounds))
            }.id("Today")
            Section("Last seven days • \(days.reduce(0) { $0 + $1.minutes }) min") {
                Chart(days) { day in
                    BarMark(x:.value("Day",day.id,unit:.day),y:.value("Minutes",day.minutes))
                        .foregroundStyle(Atlas.metal).cornerRadius(5)
                }.frame(height:160)
                Text("Completed rounds count on the day they finish. Breaks and unfinished rounds are excluded.").font(.caption)
            }
            Section("Recent rounds") {
                if clock.model.history.isEmpty { Text("Finish a round to see it here.") }
                ForEach(clock.model.history.suffix(50).reversed()) { item in
                    LabeledContent {
                        Text("\(item.minutes) min").monospacedDigit()
                    } label: {
                        Text(item.pomodoro ? "Pomodoro" : "Single focus")
                        Text(item.date.formatted()).font(.caption)
                    }
                }
            }.id("Recent rounds")
            if !clock.model.history.isEmpty {
                Button("Clear focus history",role:.destructive) { clear = true }
            }
        }
        .pageIdentity("FocusClockStats").navigationTitle("Focus history")
        .confirmationDialog("Delete all completed rounds on this device?",isPresented:$clear,titleVisibility:.visible) {
            Button("Delete history",role:.destructive) { Task { await clock.clearHistory() } }
        }
    }
}
