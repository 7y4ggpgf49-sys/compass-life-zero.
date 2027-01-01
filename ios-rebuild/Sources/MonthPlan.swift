import SwiftUI
import SwiftData
import EventKit
import Combine

struct MonthPlan: View {
    @StateObject private var source = CompassCalendar()
    @Query(sort:\CompassTask.dueDate) private var tasks: [CompassTask]
    @State private var focus = Date()
    @State private var events: [EKEvent] = []
    @State private var calendars: [EKCalendar] = []
    @State private var hidden = Set<String>()
    @State private var move:CalendarEditor.Selection?
    @State private var moveDate = Date()
    @State private var editing: CalendarEditor.Selection?
    @State private var editingTask: CompassTask?
    @State private var adding = false
    @State private var week = false
    @AppStorage("saved.MonthPlan.showCompleted") private var showCompleted = false
    @State private var connected = UserDefaults.standard.bool(forKey:"monthPlan.appleCalendar") &&
        EKEventStore.authorizationStatus(for:.event) == .fullAccess
    @State private var loading = false
    @State private var refresh = UUID()
    @State private var message = ""
    @State private var search = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var textSize
    private let cal = Calendar.current
    private var period: DateInterval {
        cal.dateInterval(of:week ? .weekOfYear : .month,for:focus) ?? DateInterval(start:focus,duration:86400)
    }
    private var days: [Date] {
        let count = cal.dateComponents([.day],from:period.start,to:period.end).day ?? 1
        return (0..<max(1,count)).compactMap { cal.date(byAdding:.day,value:$0,to:period.start) }
    }
    private var key: String {
        "\(period.start.timeIntervalSinceReferenceDate)-\(period.end.timeIntervalSinceReferenceDate)-\(connected)-\(refresh)-\(phase == .active)"
    }
    private var visibleEvents: [EKEvent] {
        events.filter { item in
            !hidden.contains(item.calendar?.calendarIdentifier ?? "") &&
                (search.isEmpty || (item.title ?? "").localizedCaseInsensitiveContains(search))
        }
    }
    private var taskGroups: [Date:[CompassTask]] {
        let filtered = tasks.filter { row in
            row.dueDate >= period.start && row.dueDate < period.end &&
                (showCompleted || !row.isComplete) && (search.isEmpty || row.title.localizedCaseInsensitiveContains(search))
        }
        return Dictionary(grouping:filtered) { cal.startOfDay(for:$0.dueDate) }
    }

    var body: some View {
        CompassList {
            Section {
                Picker("Period",selection:$week) {
                    Text("Week").tag(true)
                    Text("Month").tag(false)
                }.pickerStyle(.segmented)
                HStack {
                    Button { step(-1) } label: { Image(systemName:"chevron.left") }.accessibilityLabel("Previous period")
                    Spacer()
                    DatePicker("Jump to date",selection:$focus,displayedComponents:.date).labelsHidden()
                    Spacer()
                    Button { step(1) } label: { Image(systemName:"chevron.right") }.accessibilityLabel("Next period")
                }.buttonStyle(.borderless)
                calendarGrid
                Button("Today") { focus = Date() }
            }
            NavigationLink("Task and event alerts") { NativeAlerts() }
            settings
            selectedDay
            if !search.isEmpty { matchingDays }
            workload
        }.pageIdentity("MonthPlan").navigationTitle("Plan ahead")
            .searchable(text:$search,prompt:"Find a title in this period")
            .task(id:key) { await load() }
            .onChange(of:connected) { _,enabled in
                UserDefaults.standard.set(enabled,forKey:"monthPlan.appleCalendar")
            }
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged,object:source.store)
                .debounce(for:.milliseconds(600),scheduler:RunLoop.main)) { _ in
                guard connected, phase == .active, editing == nil, move == nil, !loading,
                      Stability.Service.synchronization.enabled else { return }
                refresh = UUID()
            }
            .orbitSheet(item:$editing,onDismiss:{ refresh = UUID() }) { selection in
                CalendarEditor(selection:selection,store:source.store) { editing = nil }
            }
            .orbitSheet(item:$move,onDismiss:{ refresh = UUID() }) { item in
                CalendarMove(event:item.event,service:source,start:moveDate)
            }
            .orbitSheet(item:$editingTask) { AddTaskSheet(original:$0) }
            .orbitSheet(isPresented:$adding) { AddTaskSheet(selectedDate:focus) }
    }

    private var settings: some View {
        Section("Sources") {
            Toggle("Include completed tasks",isOn:$showCompleted)
            Toggle("Include Apple Calendar",isOn:$connected)
            if loading { ProgressView("Reading calendars") }
            if !message.isEmpty { Text(message).font(.caption) }
            if connected {
                DisclosureGroup("Calendar visibility") {
                    ForEach(calendars,id:\.calendarIdentifier) { source in
                        Toggle(source.title,isOn:Binding(
                            get:{!hidden.contains(source.calendarIdentifier)},
                            set:{ on in
                                if on { hidden.remove(source.calendarIdentifier) } else { hidden.insert(source.calendarIdentifier) }
                            }))
                    }
                }
                Button("Refresh events") { refresh = UUID() }
            }
        }
    }

    private var calendarGrid: some View {
        let groups = taskGroups
        let selected = visibleEvents
        let offset = (cal.component(.weekday,from:period.start) - cal.firstWeekday + 7) % 7
        let large = textSize.isAccessibilitySize
        return LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:large ? 1 : 7),spacing:5) {
            if !large {
                ForEach(0..<7,id:\.self) { n in
                    Text(cal.veryShortStandaloneWeekdaySymbols[(n+cal.firstWeekday-1)%7]).font(.caption2)
                }
                ForEach(0..<offset,id:\.self) { _ in Color.clear.frame(height:1) }
            }
            ForEach(days,id:\.self) { day in
                let count = groups[day]?.count ?? 0
                let meetings = entries(day,from:selected).count
                let active = cal.isDate(day,inSameDayAs:focus)
                Button { focus = day } label: {
                    VStack(spacing:3) {
                        Text(large ? day.formatted(date:.abbreviated,time:.omitted) : day.formatted(.dateTime.day()))
                        HStack(spacing:2) {
                            Circle().fill(active ? Color.white : Atlas.accent).opacity(count > 0 ? 1 : 0)
                            Circle().fill(active ? Color.white : Color.cyan).opacity(meetings > 0 ? 1 : 0)
                        }.frame(width:12,height:5)
                    }.frame(maxWidth:.infinity,minHeight:42)
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .background(active ? Atlas.accent : Atlas.panel,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
                    .accessibilityLabel("\(day.formatted(date:.long,time:.omitted)), \(count) tasks, \(meetings) events")
                    .dropDestination(for:String.self) { ids,_ in
                        guard let token = ids.first, let event = visibleEvents.first(where:{ keyFor($0) == token }),
                              !event.isAllDay,event.calendar?.allowsContentModifications == true,
                              let start = cal.date(bySettingHour:cal.component(.hour,from:event.startDate),minute:cal.component(.minute,from:event.startDate),second:0,of:day) else { return false }
                        moveDate = start
                        move = CalendarEditor.Selection(event:event)
                        return true
                    }
                    .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    private func keyFor(_ event:EKEvent) -> String {
        "event-" + String(ObjectIdentifier(event).hashValue)
    }
    private var selectedDay: some View {
        let day = cal.startOfDay(for:focus)
        let records = taskGroups[day] ?? []
        let meetings = entries(day,from:visibleEvents)
        return Section(day.formatted(date:.complete,time:.omitted)) {
            if records.isEmpty && meetings.isEmpty { Text("No matching items.").foregroundStyle(.secondary) }
            ForEach(records) { task in
                Button { editingTask = task } label: {
                    Label(task.dueDate.formatted(date:.omitted,time:.shortened) + " · " + task.title,
                          systemImage:task.isComplete ? "checkmark.circle.fill" : "circle")
                }
            }
            ForEach(Array(meetings.enumerated()),id:\.offset) { _, event in
                VStack(alignment:.leading) {
                    Text(event.title ?? "Untitled event").bold()
                    Text(event.isAllDay ? "All day" : event.startDate.formatted() + " – " + event.endDate.formatted()).font(.caption)
                    if event.calendar?.allowsContentModifications == true {
                        Button("Edit recurrence or delete") { editing = CalendarEditor.Selection(event:event) }.buttonStyle(.borderless)
                        if !event.isAllDay {
                            Button("Move or resize • drag onto a date") {
                                moveDate = event.startDate
                                move = CalendarEditor.Selection(event:event)
                            }.buttonStyle(.borderless).draggable(keyFor(event))
                        }
                    }
                }
            }
            Button("Add task on this day") { adding = true }
            if connected && !calendars.isEmpty {
                Button("New event in Apple editor") { create(day) }
            }
        }
    }

    private var matchingDays: some View {
        let groups = taskGroups
        let selected = visibleEvents
        return Section("Matching days") {
            ForEach(days,id:\.self) { day in
                let count = (groups[day]?.count ?? 0) + entries(day,from:selected).count
                if count > 0 {
                    Button(day.formatted(date:.abbreviated,time:.omitted) + " · \(count)") { focus = day }
                }
            }
        }
    }

    private var workload: some View {
        let groups = taskGroups
        let selected = visibleEvents
        let totals = days.map { day in (day,(groups[day]?.count ?? 0) + entries(day,from:selected).count) }
        let top = totals.sorted { $0.1 > $1.1 }.prefix(3)
        let clear = totals.filter { $0.1 == 0 }.map { $0.0 }
        return Section("Workload • visible items") {
            Text("Gold dots show tasks. Blue dots show events. Searches and source filters affect these totals.").font(.caption)
            ForEach(Array(top),id:\.0) { day,count in
                if count > 0 {
                    Button(day.formatted(date:.abbreviated,time:.omitted) + " · \(count) items") { focus = day }
                }
            }
            DisclosureGroup("Days with no visible items • \(clear.count)") {
                ForEach(clear,id:\.self) { day in
                    Button(day.formatted(date:.long,time:.omitted)) { focus = day }
                }
            }
        }
    }

    private func entries(_ day:Date,from events:[EKEvent]) -> [EKEvent] {
        guard let end = cal.date(byAdding:.day,value:1,to:day) else { return [] }
        return events.filter { $0.startDate < end && $0.endDate > day }
    }
    private func step(_ amount:Int) {
        if let next = cal.date(byAdding:week ? .weekOfYear : .month,value:amount,to:focus) { focus = next }
    }
    @MainActor private func load() async {
        events = []
        calendars = []
        message = ""
        loading = false
        guard connected, phase == .active else { return }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let result = try await source.events(in:period)
            guard !Task.isCancelled, connected else { return }
            events = result
            calendars = source.store.calendars(for:.event)
        } catch { if !Task.isCancelled { message = error.localizedDescription } }
    }
    private func create(_ day:Date) {
        guard let destination = source.store.defaultCalendarForNewEvents,
              let start = cal.date(bySettingHour:9,minute:0,second:0,of:day) else {
            message = "Choose a default calendar in Settings first."; return
        }
        let item = EKEvent(eventStore:source.store)
        item.calendar = destination
        item.startDate = start
        item.endDate = start.addingTimeInterval(1800)
        editing = CalendarEditor.Selection(event:item)
    }
}
