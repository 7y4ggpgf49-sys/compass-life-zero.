import WidgetKit
import SwiftUI

struct CompassEntry: TimelineEntry {
    let date: Date
}
struct CompassProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompassEntry { CompassEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (CompassEntry) -> Void) {
        completion(CompassEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CompassEntry>) -> Void) {
        completion(Timeline(entries: [CompassEntry(date: Date())], policy: .never))
    }
}
struct CompassWidgetView: View {
    @Environment(\.widgetFamily) var family
    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "location.north.circle").font(.title2).widgetAccentable()
            } else if family == .accessoryInline {
                Label("Compass", systemImage: "location.north.circle")
            } else if family == .accessoryRectangular {
                VStack(alignment: .leading) {
                    Label("Compass", systemImage: "location.north.circle")
                    Text("Open private companion").font(.caption)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "location.north.circle").font(.largeTitle)
                        .foregroundStyle(Color(red: 0.8, green: 0.65, blue: 0.3))
                    Text("COMPASS").font(.headline)
                    Text("Open your private companion").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "compasscompanion://open"))
    }
}
@main
struct CompassWidget: Widget {
    let kind = "CompassLaunchWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompassProvider()) { _ in CompassWidgetView() }
            .configurationDisplayName("Compass")
            .description("Open Compass without exposing any vault data.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline, .accessoryRectangular])
    }
}
