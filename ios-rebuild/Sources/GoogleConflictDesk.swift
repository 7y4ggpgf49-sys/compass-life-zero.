import SwiftUI
import EventKit

struct GoogleConflictDesk: View {
    typealias Event = GoogleAgenda.Appointment
    private struct Move:Identifiable {
        let id = UUID()
        let event:Event
        let before:DateInterval
        let after:DateInterval
        let origin:String
    }
    private struct Match:Identifiable {
        let event:Event
        let span:DateInterval
        let conflicts:[String]
        let options:[Date]
        var id:String { event.id }
    }
    @EnvironmentObject private var backend:CompassBackend
    @State private var matches = [Match]()
    @State private var proposed:Move?
    @State private var status = ""
    @State private var busy = false
    @State private var includeApple = false
    @StateObject private var apple = CompassCalendar()
    @Environment(\.scenePhase) private var phase

    var body:some View {
        CompassList {
            if !matches.isEmpty {
                let movable = matches.filter { !$0.options.isEmpty }.count
                ProgressView(value:Double(movable),total:Double(matches.count)) {
                    Text("\(movable) of \(matches.count) conflicts have alternative times")
                }.padding().compassCard().fridayLens(.deadline)
            }
            Section("Overlapping events") {
                Text("Checks busy events over the next 75 days. Move only future timed Google events you organize without guests or recurrence. Shared, locked and all-day events still block time.")
                Toggle("Include Apple conflicts",isOn:$includeApple)
                Button("Find conflicts") { Task { await review() } }
                Text("Alternatives preserve duration between 8 AM and 8 PM in " + TimeZone.current.identifier + ". Apple data stays on this device.").font(.caption)
                if busy { ProgressView() }
                if !status.isEmpty { Text(status) }
            }
            ForEach(matches) { item in details(item) }
        }.pageIdentity("GoogleConflictDesk").navigationTitle("Resolve overlaps").disabled(busy)
        .onChange(of:includeApple) { _,_ in clear() }
        .onChange(of:backend.baseURL) { _,_ in clear() }
        .onChange(of:phase) { _,state in if state == .background { clear() } }
        .alert(item:$proposed) { move in confirmation(move) }
    }
    private func confirmation(_ move:Move) -> Alert {
        let from = move.before.start.formatted()
        let to = move.after.start.formatted()
        let end = move.after.end.formatted()
        let description = "\(move.event.title)\nFrom \(from)\nTo \(to) – \(end)\n\(move.origin)"
        return Alert(title:Text("Move Google event?"),message:Text(verbatim:description),
                     primaryButton:.default(Text("Move event")) { Task { await publish(move) } },secondaryButton:.cancel())
    }
    private func details(_ match:Match) -> some View {
        Section(match.event.title) {
            Text(match.span.start.formatted() + " – " + match.span.end.formatted())
            Text("Overlaps " + match.conflicts.joined(separator:", "))
            if match.event.moveTag == nil { Text("Review this event in Google Calendar.").font(.footnote) }
            else if match.options.isEmpty { Text("No openings found within two weeks.") }
            ForEach(match.options,id:\.self) { date in
                Button("Review " + date.formatted()) {
                    proposed = Move(event:match.event,before:match.span,after:DateInterval(start:date,duration:match.span.duration),origin:backend.baseURL)
                }
            }
        }
    }
    private func clear() { matches = []; status = ""; proposed = nil }
    private func appleSpans(_ range:DateInterval) async throws -> [DateInterval] {
        guard includeApple else { return [] }
        return try await apple.events(in:range).compactMap { item in
            guard item.status != .canceled, item.availability != .free,item.endDate > item.startDate else { return nil }
            return DateInterval(start:item.startDate,end:item.endDate)
        }
    }

    private func review() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        clear()
        let origin = backend.baseURL
        let now = Date()
        do {
            let result = try await GoogleAgenda.fetch(backend)
            guard result.includesAllDay == true else { throw VaultProblem("Update the backend for full conflict checks.") }
            let agenda = try result.events.filter { $0.free != true }.map { event -> (Event,DateInterval) in
                guard let span = event.range else { throw URLError(.cannotParseResponse) }
                return (event,span)
            }
            let local = try await appleSpans(DateInterval(start:now,duration:89*86400))
            guard origin == backend.baseURL,phase == .active else { return }
            let ordered = agenda.sorted { $0.1.start < $1.1.start }
            for (event,span) in ordered where span.start > now && span.start < now.addingTimeInterval(75*86400) {
                if matches.count == 40 { break }
                let other = ordered.filter { $0.0.id != event.id }
                var names = other.filter { $0.1.start < span.end && $0.1.end > span.start }.map { $0.0.title }
                if local.contains(where:{ $0.start < span.end && $0.end > span.start && $0 != span }) { names.append("Apple Calendar") }
                guard !names.isEmpty else { continue }
                let horizon = now.addingTimeInterval(89*86400)
                let options = event.moveTag == nil ? [] : ReliabilityPolicy.openings(after:span.end,duration:span.duration,busy:other.map { $0.1 } + local)
                    .filter { $0.addingTimeInterval(span.duration) <= horizon }
                matches.append(Match(event:event,span:span,conflicts:names,options:options))
            }
            matches.sort { $0.span.start < $1.span.start }
            status = matches.isEmpty ? "No overlapping Google events found." : "Showing up to 40 overlaps. Review each move separately and refresh after a change."
        } catch { status = error.localizedDescription }
    }

    private func publish(_ move:Move) async {
        struct Receipt:Decodable { let id:String; let moved:Bool }
        guard let tag = move.event.moveTag,!busy,move.origin == backend.baseURL,phase == .active else { return }
        busy = true
        defer { busy = false }
        matches = []
        do {
            let local = try await appleSpans(move.after)
            guard local.isEmpty,move.origin == backend.baseURL,phase == .active else { throw VaultProblem("The calendars or connection changed.") }
            let receipt:Receipt = try await backend.post("/calendar/move",body:[
                "id":move.event.id,"tag":tag,"confirm":"MOVE",
                "start":move.after.start.ISO8601Format(),"end":move.after.end.ISO8601Format()
            ])
            guard receipt.id == move.event.id && receipt.moved else { throw URLError(.badServerResponse) }
            status = "Moved. Refresh to check the updated calendar."
        } catch { status = error.localizedDescription + " Refresh Google Calendar before retrying." }
    }
}
