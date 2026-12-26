import SwiftUI
import WidgetKit

struct CompassWatchComplicationEntry: TimelineEntry {
    let date: Date
    let completed: Int
    let total: Int
}

struct CompassWatchComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompassWatchComplicationEntry {
        CompassWatchComplicationEntry(date: .now, completed: 0, total: 0)
    }
    func getSnapshot(in context: Context, completion: @escaping (CompassWatchComplicationEntry) -> Void) {
        completion(CompassWatchComplicationEntry(date: .now, completed: 0, total: 0))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CompassWatchComplicationEntry>) -> Void) {
        let shared = UserDefaults(suiteName: "group.com.compasslifezero.watch")
        let entry = CompassWatchComplicationEntry(date: .now, completed: shared?.integer(forKey: "completed") ?? 0, total: shared?.integer(forKey: "total") ?? 0)
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(900))))
    }
}

struct CompassWatchComplication: Widget {
    let kind = "CompassWatchProgress"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompassWatchComplicationProvider()) { entry in
            VStack {
                Image(systemName: "location.north.circle.fill")
                Text(entry.total == 0 ? "Compass" : "\(entry.completed)/\(entry.total)")
            }
        }
        .configurationDisplayName("Compass Progress")
        .description("Open Compass tasks and daily progress.")
        #if os(watchOS)
        .supportedFamilies([.accessoryCircular, .accessoryInline, .accessoryCorner])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

@main
struct CompassWatchWidgetBundle: WidgetBundle {
    var body: some Widget {
        CompassWatchComplication()
    }
}
