import SwiftUI
import WidgetKit

private let compassGroup = "group.com.compasslifezero.rebuilt"

struct CompassWidgetEntry: TimelineEntry {
    let date: Date
    let openTasks: Int
    let goals: Int
}

struct CompassWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompassWidgetEntry {
        CompassWidgetEntry(date: .now, openTasks: 3, goals: 2)
    }

    func getSnapshot(in context: Context, completion: @escaping (CompassWidgetEntry) -> Void) {
        completion(readEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CompassWidgetEntry>) -> Void) {
        let entry = readEntry()
        completion(Timeline(entries: [entry], policy: .after(Date.now.addingTimeInterval(900))))
    }

    private func readEntry() -> CompassWidgetEntry {
        let defaults = UserDefaults(suiteName: compassGroup)
        return CompassWidgetEntry(
            date: .now,
            openTasks: max(0, defaults?.integer(forKey: "openTasks") ?? 0),
            goals: max(0, defaults?.integer(forKey: "openGoals") ?? 0)
        )
    }
}

struct CompassWidgetView: View {
    let entry: CompassWidgetEntry
    @Environment(\.widgetFamily) private var family

    private let gold = Color(red: 0.82, green: 0.68, blue: 0.39)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COMPASS")
                .font(.caption2.weight(.semibold))
                .tracking(2)
                .foregroundStyle(gold)
            if family == .systemSmall {
                metric("OPEN TASKS", value: entry.openTasks)
                metric("ACTIVE GOALS", value: entry.goals)
            } else {
                HStack(spacing: 12) {
                    metric("OPEN TASKS", value: entry.openTasks)
                    Spacer()
                    metric("ACTIVE GOALS", value: entry.goals)
                }
                Spacer(minLength: 0)
                Text("Your day, in focus.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(entry.date, style: .time)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding()
        .containerBackground(.black, for: .widget)
    }

    private func metric(_ label: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(size: 27, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 8, weight: .medium))
                .tracking(0.8)
                .foregroundStyle(.secondary)
        }
    }
}

struct CompassWidget: Widget {
    let kind = "CompassSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompassWidgetProvider()) { entry in
            CompassWidgetView(entry: entry)
        }
        .configurationDisplayName("Compass Summary")
        .description("See your open tasks and active goals.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

import ActivityKit

@main struct CompassWidgets: WidgetBundle {
    var body: some Widget {
        CompassWidget()
        CompassFocusWidget()
    }
}
struct CompassFocusWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:FocusAttributes.self) { context in
            HStack {
                Label("Compass focus",systemImage:"scope").bold()
                Spacer()
                Text(timerInterval:context.attributes.started...context.state.end,countsDown:true)
                    .monospacedDigit().frame(width:100)
            }.padding().activityBackgroundTint(.black).foregroundStyle(.yellow)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Focus",systemImage:"scope") }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval:context.attributes.started...context.state.end,countsDown:true)
                        .frame(width:88)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(timerInterval:context.attributes.started...context.state.end,countsDown:false).tint(.yellow)
                }
            } compactLeading: { Image(systemName:"scope").foregroundStyle(.yellow) }
            compactTrailing: {
                Text(timerInterval:context.attributes.started...context.state.end,countsDown:true)
                    .font(.caption2).frame(width:48)
            } minimal: { Image(systemName:"scope") }
        }
    }
}
