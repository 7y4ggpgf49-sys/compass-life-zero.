import SwiftUI
import SwiftData
import EventKit

struct PlanningOptions: Codable, Equatable {
    struct Reservation: Identifiable, Codable, Equatable {
        var id = UUID()
        var weekday: Int
        var start: Int
        var end: Int
    }

    var start = 480
    var end = 1260
    var duration = 30
    var buffer = 0
    var overrides: [UUID: Int] = [:]
    var reserved: [Reservation] = []

    static let key = "compass.planning.options.v1"
    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        var valid = saved
        valid.reserved.removeAll { !(1...7).contains($0.weekday) || $0.start < 0 || $0.end > 1440 || $0.end <= $0.start }
        valid.buffer = min(60,max(0,saved.buffer))
        valid.duration = max(5,min(480,saved.duration))
        valid.overrides = saved.overrides.filter { (5...480).contains($0.value) }
        valid.start = min(1439,max(0,saved.start))
        valid.end = min(1440,max(0,saved.end))
        return valid
    }

    func unavailable(_ day:Date,cal:Calendar = .current) -> [DateInterval] {
        let startOfDay = cal.startOfDay(for:day)
        guard let tomorrow = cal.date(byAdding:.day,value:1,to:startOfDay) else { return [] }
        func at(_ minute:Int) -> Date {
            if minute == 1440 { return tomorrow }
            return cal.date(bySettingHour:minute/60,minute:minute%60,second:0,of:day) ?? startOfDay
        }
        var spans = reserved.filter { $0.weekday == cal.component(.weekday,from:day) }.map { ($0.start,$0.end) }
        spans += [(0,start),(end,1440)]
        return spans.compactMap { pair in
            let a = at(pair.0), b = at(pair.1)
            return b > a ? DateInterval(start:a,end:b) : nil
        }
    }
}

private struct SuggestedBlock: Identifiable {
    let id: UUID
    let title: String
    var interval: DateInterval
    let calendarID: String
    let calendarName: String
    let zone: String

    var label: String {
        interval.start.formatted(date: .abbreviated, time: .shortened) + " – " +
        interval.end.formatted(date: .omitted, time: .shortened)
    }
}

struct AdaptivePlanner: View {
    @StateObject private var service = CompassCalendar()
    @EnvironmentObject private var googleAPI:CompassBackend
    @State private var includeGoogle = false
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query private var plans: [TaskPlan]
    @State private var day = Date()
    @State private var options = PlanningOptions.load()
    @State private var weekday = Calendar.current.component(.weekday, from: .now)
    @State private var from = 720
    @State private var until = 780
    @State private var suggestions: [SuggestedBlock] = []
    @State private var occupied:[DateInterval] = []
    @State private var pending: SuggestedBlock?
    @State private var status = ""
    @State private var working = false
    @State private var operation: Task<Void, Never>?

    private var eligible: [CompassTask] {
        let calendar = Calendar.current
        let complete = Set(tasks.filter(\.isComplete).map(\.id))
        let info = Dictionary(plans.map { ($0.taskID, $0) }, uniquingKeysWith: { first, _ in first })
        let links = info.mapValues { $0.requirements }
        return tasks.filter { task in
            guard !task.isComplete, !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  calendar.compare(task.dueDate, to: day, toGranularity: .day) != .orderedDescending else { return false }
            guard let needed = try? TaskDependencies.ancestors(of:task.id,links:links) else { return false }
            return needed.isSubset(of:complete)
        }.sorted { a, b in
            let priority = (info[a.id]?.priority ?? 1, info[b.id]?.priority ?? 1)
            return priority.0 == priority.1 ? a.dueDate < b.dueDate : priority.0 > priority.1
        }
    }

    var body: some View {
        CompassForm {
            NavigationLink("Review overdue dates by daily capacity") { CapacityPlanner() }
            Section("Planning window • local time") {
                DatePicker("Day", selection: $day, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                clock("Start", $options.start)
                clock("Finish", $options.end)
                duration("Task length", $options.duration)
                Stepper("Travel gap • \(options.buffer) min", value: $options.buffer, in: 0...60, step: 5)
            }
            Section {
                DisclosureGroup("Weekly unavailable hours") {
                    Picker("Weekday", selection: $weekday) {
                        ForEach(1...7, id: \.self) { number in
                            Text(Calendar.current.weekdaySymbols[number - 1]).tag(number)
                        }
                    }
                    clock("From", $from)
                    clock("Until", $until)
                    Button("Reserve every week") {
                        @MainActor func reserve(_ day:Int,_ a:Int,_ b:Int) {
                            if a < b && !options.reserved.contains(where:{ $0.weekday == day && $0.start == a && $0.end == b }) {
                                options.reserved.append(.init(weekday:day,start:a,end:b))
                            }
                        }
                        reserve(weekday,from,from > until ? 1440 : until)
                        if from > until { reserve(weekday%7+1,0,until) }
                    }.disabled(from == until)
                    if from > until { Text("Overnight • this saves two reservations, one on each day.").font(.caption) }
                    ScrollView(.horizontal) {
                        HStack(alignment:.top) {
                            ForEach(1...7,id:\.self) { n in
                                VStack {
                                    Text(Calendar.current.shortWeekdaySymbols[n-1]).bold()
                                    ForEach(options.reserved.filter { $0.weekday == n }) { rule in
                                        Text(time(rule.start)+"–"+time(rule.end)).font(.caption2).padding(4).background(.thinMaterial,in:Capsule())
                                    }
                                }
                            }
                        }
                    }
                    ForEach(options.reserved) { rule in
                        Button(role: .destructive) { options.reserved.removeAll { $0.id == rule.id } } label: {
                            Label(Calendar.current.shortWeekdaySymbols[rule.weekday - 1] + " " + time(rule.start) + "–" + time(rule.end), systemImage: "trash")
                        }
                    }
                }
                DisclosureGroup("Task lengths (\(eligible.count))") {
                    ForEach(eligible) { task in
                        duration(task.title, Binding(
                            get: { options.overrides[task.id] ?? options.duration },
                            set: { options.overrides[task.id] = $0 }))
                    }
                    Button("Use default length for all tasks") { options.overrides = [:] }
                }
            } footer: {
                Text("Open tasks due by this date with completed prerequisites are ranked by priority, then due date. Busy events, weekly reservations and travel gaps are excluded.")
            }
            Section {
                Toggle("Include Google busy times",isOn:$includeGoogle).onChange(of:includeGoogle) { _,_ in reset() }
                Text("When enabled, reloads your linked Google calendar before suggesting and saving. No event details are sent to AI.").font(.caption)
                Button("Find openings in Calendar") { start() }
                    .disabled(options.start >= options.end || eligible.isEmpty)
                if working { ProgressView() }
                if options.start >= options.end { Text("Choose a finish after the start.") }
                else if eligible.isEmpty { Text("No eligible tasks. Try a later day or complete prerequisites.") }
                if !status.isEmpty { Text(status).font(.callout) }
                if !suggestions.isEmpty {
                    Text("Drag a title onto a time below or adjust its start and length. Red blocks conflict with another commitment.").font(.caption)
                    ForEach(suggestions) { item in
                        proposed(Binding(get:{ suggestions.first(where:{ $0.id == item.id }) ?? item },set:{ updated in
                            guard let index = suggestions.firstIndex(where:{ $0.id == item.id }) else { return }
                            suggestions[index] = updated
                        }))
                    }
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Array(stride(from:options.start,to:options.end,by:15)),id:\.self) { minute in
                                Text(time(minute)).padding(10).background(.thinMaterial,in:Capsule())
                                    .dropDestination(for:String.self) { ids,_ in
                                        guard let value = ids.first,let i = suggestions.firstIndex(where:{ $0.id.uuidString == value }),
                                              let date = Calendar.current.date(bySettingHour:minute/60,minute:minute%60,second:0,of:day) else { return false }
                                        suggestions[i].interval = DateInterval(start:date,duration:suggestions[i].interval.duration)
                                        return true
                                    }
                            }
                        }
                    }
                }
            } footer: {
                Text("Review each proposal before saving. The task title becomes visible to anyone with access to the destination calendar. Tasks remain open.")
            }
        }
        .disabled(working)
        .pageIdentity("AdaptivePlanner").navigationTitle("Adaptive planner")
        .onDisappear { operation?.cancel() }
        .onChange(of: day) { _, _ in reset() }
        .onChange(of: options) { _, value in
            reset()
            if let data = try? JSONEncoder().encode(value) {
                UserDefaults.standard.set(data, forKey: PlanningOptions.key)
            }
        }
        .alert("Add event to Calendar?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { block in
            Button("Add event") { start(block) }
            Button("Cancel", role: .cancel) {}
        } message: { block in
            Text("\(block.title)\n\(block.label)\nCalendar • \(block.calendarName)")
        }
    }

    private func proposed(_ binding:Binding<SuggestedBlock>) -> some View {
        let block = binding.wrappedValue
        let range = block.interval
        let busy = occupied + suggestions.filter { $0.id != block.id }.map(\.interval)
        let conflict = range.start <= .now || !Calendar.current.isDate(range.end,inSameDayAs:day) ||
            TaskCadence.overlaps(range,busy:busy,buffer:options.buffer)
        return VStack(alignment:.leading) {
            Text(block.title).bold().draggable(block.id.uuidString)
            DatePicker("Start",selection:Binding(get:{ range.start },set:{ date in
                binding.wrappedValue.interval = DateInterval(start:date,duration:range.duration)
            }),displayedComponents:.hourAndMinute)
            Stepper("\(Int(range.duration/60)) min",value:Binding(get:{ Int(range.duration/60) },set:{ value in
                binding.wrappedValue.interval = DateInterval(start:range.start,duration:Double(value)*60)
            }),in:5...480,step:5)
            ProgressView(value:range.duration,total:28800).tint(conflict ? Color.red : Atlas.accent)
            if conflict { Label("Conflict • adjust time",systemImage:"exclamationmark.triangle").foregroundStyle(.red) }
            Button("Review • "+block.label) { pending = block }.disabled(conflict)
        }.padding(10).compassCard()
    }

    private func reset() { suggestions = []; status = "" }
    private func time(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    private func clock(_ title: String, _ binding: Binding<Int>) -> some View {
        Picker(title, selection: binding) {
            ForEach(0..<96, id: \.self) { index in Text(time(index * 15)).tag(index * 15) }
        }
    }

    private func duration(_ title: String, _ binding: Binding<Int>) -> some View {
        Picker(title, selection: binding) {
            ForEach([15, 30, 45, 60, 90, 120], id: \.self) { minutes in Text("\(minutes) min").tag(minutes) }
        }
    }

    private func start(_ approved: SuggestedBlock? = nil) {
        guard !working else { return }
        working = true
        operation = Task { @MainActor in
            defer { working = false }
            do { try await plan(approved) }
            catch is CancellationError { return }
            catch { suggestions = []; status = error.localizedDescription }
        }
    }

    @MainActor
    private func plan(_ approved: SuggestedBlock?) async throws {
        reset()
        let cal = Calendar.current
        let gap = TimeInterval(options.buffer * 60)
        guard let range = cal.dateInterval(of: .day, for: day), range.end > .now else {
            status = "Choose today or a future day."
            return
        }
        let query = DateInterval(start: range.start.addingTimeInterval(-gap), end: range.end.addingTimeInterval(gap))
        let events = try await service.events(in: query)
        try Task.checkCancellation()
        guard let target = service.store.defaultCalendarForNewEvents, target.allowsContentModifications else {
            status = "Choose a writable default calendar in Settings."
            return
        }
        let weekday = cal.component(.weekday, from: day)
        let reservations = options.reserved.filter { $0.weekday == weekday }
        let names = Set(events.filter { $0.startDate < range.end && $0.endDate > range.start }
            .map { ($0.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        var busy = events.filter { $0.availability != .free }.map { DateInterval(start: $0.startDate, end: $0.endDate) }

        if includeGoogle {
            busy += try await GoogleAgenda.occupied(googleAPI,in:query)
            try Task.checkCancellation()
        }
        occupied = busy + options.unavailable(day)
        // Iterate real instants so skipped and repeated local hours follow the selected day.
        func minute(_ date: Date) -> Int { cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date) }
        func available(_ slot: DateInterval) -> Bool {
            guard slot.start > .now, slot.end < range.end,
                  minute(slot.start) >= options.start, minute(slot.end) <= options.end,
                  cal.timeZone.secondsFromGMT(for: slot.start) == cal.timeZone.secondsFromGMT(for: slot.end),
                  !reservations.contains(where: { minute(slot.start) < $0.end + options.buffer && minute(slot.end) > $0.start - options.buffer })
            else { return false }
            return !busy.contains { slot.start < $0.end.addingTimeInterval(gap) && slot.end > $0.start.addingTimeInterval(-gap) }
        }

        let candidates = eligible.filter { !names.contains($0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
        if let block = approved {
            guard block.zone == cal.timeZone.identifier, block.calendarID == target.calendarIdentifier,
                  block.calendarName == target.title,
                  candidates.contains(where: { $0.id == block.id && $0.title == block.title }),
                  available(block.interval) else {
                status = "Task, calendar or availability changed. Find openings again."
                return
            }
            let event = EKEvent(eventStore: service.store)
            event.calendar = target
            event.title = block.title
            event.startDate = block.interval.start
            event.endDate = block.interval.end
            try service.store.save(event, span: .thisEvent, commit: true)
            status = "Saved \(block.title) to \(target.title). Find openings again to replan remaining tasks."
            return
        }

        let earliest = Date().addingTimeInterval(300)
        for task in candidates.prefix(20) {
            let seconds = TimeInterval((options.overrides[task.id] ?? options.duration) * 60)
            var cursor = range.start
            while cursor < range.end {
                let slot = DateInterval(start: cursor, duration: seconds)
                if cursor >= earliest && available(slot) && !TaskCadence.overlaps(slot,busy:occupied,buffer:options.buffer) {
                    suggestions.append(SuggestedBlock(id: task.id, title: task.title, interval: slot,
                        calendarID: target.calendarIdentifier, calendarName: target.title, zone: cal.timeZone.identifier))
                    busy.append(slot)
                    break
                }
                cursor = cursor.addingTimeInterval(900)
            }
            if suggestions.count == 20 { break }
        }
        status = suggestions.isEmpty ? "No available blocks. Check busy events, existing titles, and task lengths." :
            "Up to twenty suggestions for the first 20 unscheduled tasks. Tap a time to review."
    }
}
