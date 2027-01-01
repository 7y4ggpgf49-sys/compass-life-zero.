import SwiftUI

struct FridayAlertReader: View {
    @ObservedObject private var hub = AlertHub.shared
    @EnvironmentObject private var voice: CompassVoice
    @AppStorage("friday.reader.kind") private var kind = ""
    @State private var scope = 0
    @State private var reading: Task<Void,Never>?
    @State private var status = ""
    private var entries: [String] {
        if scope == 2 {
            return hub.upcoming.filter { kind.isEmpty || $0.kind.rawValue == kind }.map { $0.date.formatted() + " • " + $0.title }
        }
        return hub.archive.history.filter { (scope == 1 || !$0.read) && (kind.isEmpty || $0.plan.kind.rawValue == kind) }.map { $0.date.formatted() + " • " + $0.plan.title }
    }
    var body: some View {
        CompassList {
            HStack {
                Image(systemName:reading == nil ? "speaker.wave.2" : "waveform").font(.title)
                Text("\(entries.count) alerts in queue").font(.headline)
                Spacer()
                if reading != nil { ProgressView().accessibilityLabel("Reading alerts") }
            }.padding().compassCard()
            Picker("Compass alerts",selection:$scope) {
                Text("Unread").tag(0)
                Text("History").tag(1)
                Text("Next").tag(2)
            }.pickerStyle(.segmented)
            Picker("Category",selection:$kind) {
                Text("All").tag("")
                ForEach(AlertKind.allCases) { category in Text(category.label).tag(category.rawValue) }
            }
            Button("Read first ten aloud") { play(Array(entries.prefix(10))) }.disabled(entries.isEmpty || reading != nil)
            if reading != nil { Button("Stop") { stop() } }
            Text(status)
            Text("For follow-ups outside Compass, use Continue Friday on device repeatedly in Shortcuts. It requires Apple Intelligence and keeps two turns for up to two idle minutes. Say end conversation to clear them.").font(.caption)
            Text("Tap one alert to read it aloud. Try asking Friday “Read my alerts” for unread Compass items.").font(.caption)
            let rows = entries
            ForEach(rows.indices,id:\.self) { index in Button(rows[index]) { play([rows[index]]) }.disabled(reading != nil) }
        }.pageIdentity("FridayAlertReader").navigationTitle("Listen to alerts").onDisappear { stop() }
    }
    private func stop() {
        if let reading { reading.cancel(); voice.stop() }
    }
    private func play(_ lines:[String]) {
        reading = Task { @MainActor in
            defer { reading = nil }
            do { for line in lines { try Task.checkCancellation(); try await voice.speak(line) } }
            catch { if !Task.isCancelled { status = error.localizedDescription } }
        }
    }
}
