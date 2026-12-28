import WidgetKit
import SwiftUI

struct WristDay: TimelineEntry {
    var date: Date
}
struct WristProvider: TimelineProvider {
    func placeholder(in context:Context) -> WristDay { WristDay(date:Date()) }
    func getSnapshot(in context:Context,completion:@escaping (WristDay)->Void) { completion(placeholder(in:context)) }
    func getTimeline(in context:Context,completion:@escaping (Timeline<WristDay>)->Void) {
        let now = Date()
        completion(Timeline(entries:(0..<24).map { WristDay(date:now.addingTimeInterval(Double($0)*1800)) },policy:.atEnd))
    }
}
struct WristFace: View {
    @Environment(\.widgetFamily) private var family
    let entry: WristDay
    var body: some View {
        let day = Calendar.current.ordinality(of:.day,in:.year,for:entry.date) ?? 1
        let count = Calendar.current.range(of:.day,in:.year,for:entry.date)?.count ?? 365
        Group {
            if family == .accessoryCircular {
                Gauge(value:Double(day),in:0...Double(count)) { Text("Day") }
                    currentValueLabel: { Text("\(day)") }.gaugeStyle(.accessoryCircular)
            } else {
                VStack(alignment:.leading) {
                    Text("Compass • Day \(day)").font(.headline)
                    ProgressView(value:Double(day),total:Double(count))
                    Text("Open daily briefing").font(.caption)
                }
            }
        }.containerBackground(.black,for:.widget)
        .accessibilityLabel("Compass. Day \(day) of \(count). Open daily briefing.")
    }
}
@main struct CompassWristWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"CompassYear",provider:WristProvider()) { WristFace(entry:$0) }
            .configurationDisplayName("Compass year")
            .description("Year progress and quick access to your briefing.")
            .supportedFamilies([.accessoryCircular,.accessoryRectangular])
    }
}
