import SwiftUI
import WidgetKit

// Static launcher by design. No bank, health, calendar or vault information on a locked screen.
struct CompassEntry: TimelineEntry { let date: Date }
struct CompassProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompassEntry { CompassEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (CompassEntry) -> Void) { completion(CompassEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CompassEntry>) -> Void) { completion(Timeline(entries: [CompassEntry(date: Date())], policy: .never)) }
}
struct CompassWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: CompassEntry
    var body: some View {
        Group {
            if family == .accessoryCircular {
                ZStack { AccessoryWidgetBackground(); Image(systemName: "safari").font(.title2) }
            } else if family == .accessoryRectangular {
                HStack { Image(systemName: "safari"); VStack(alignment: .leading) { Text("COMPASS").font(.caption.bold()); Text("Open Life OS").font(.caption2) } }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "safari").font(.largeTitle).foregroundStyle(Color(red: 0.84, green: 0.71, blue: 0.42))
                    Spacer(minLength: 0)
                    Text("COMPASS").font(.headline.bold()).foregroundStyle(.white)
                    Text("Open your Life OS").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }.containerBackground(for: .widget) { Color(red: 0.06, green: 0.06, blue: 0.06) }
    }
}
@main struct CompassLauncherWidget: Widget {
    let kind = "CompassLauncher"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompassProvider()) { entry in CompassWidgetView(entry: entry) }
            .configurationDisplayName("Compass")
            .description("Open your protected personal dashboard without displaying private data.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
