import SwiftUI
import MapKit

struct LifePlaceSearch: View {
    @Binding var entry: LifeEntry
    @EnvironmentObject private var api:CompassBackend
    @State private var query = ""
    @State private var subject = "Attractions"
    @State private var places:[MKMapItem] = []
    @State private var status = ""
    @State private var busy = false
    private struct Weather: Decodable {
        struct Period:Decodable { let name,detail:String }
        let periods:[Period]?
    }
    var body: some View {
        DisclosureGroup("Scout a location") {
            TextField("City, neighborhood or landmark",text:$query).guideField("City, neighborhood or landmark",empty:query.isEmpty)
            Picker("Find",selection:$subject) {
                ForEach(["Attractions","Restaurants","Hotels","Parks","Scenic viewpoints","Museums","Gas stations","Campgrounds","Apartments"],id:\.self) { Text($0) }
            }
            Button("Search Apple Maps") { Task { await search() } }.disabled(query.isEmpty || busy)
            Text("Apple Maps receives the place and category you enter. US forecasts send coordinates to your Compass weather connection.").font(.caption)
            if busy { ProgressView() }
            if !status.isEmpty { Text(verbatim:status) }
            ForEach(places.indices,id:\.self) { i in
                let item = places[i]
                let name = item.name ?? "Place"
                let address = item.placemark.title ?? ""
                VStack(alignment:.leading) {
                    Text(verbatim:name).bold()
                    Text(verbatim:address).font(.caption)
                    Menu("Use this place") {
                        Button("Add to plan") {
                            if entry.title.isEmpty { entry.title = name }
                            if entry.kind.form.details.contains("Address") { entry["Address"] = address }
                            if entry.kind.form.details.contains("Place") { entry["Place"] = name }
                            if entry.kind == .shoot { entry["Location"] = address }
                            entry.notes += "\n" + name + " • " + address
                            if let url = item.url, url.scheme == "https", entry.link.isEmpty { entry.link = url.absoluteString }
                            status = "Added to notes. Save to keep this place."
                        }
                        Button("Drive there in Maps") { item.openInMaps(launchOptions:[MKLaunchOptionsDirectionsModeKey:MKLaunchOptionsDirectionsModeDriving]) }
                        Button("Check US forecast") { Task { await weather(item) } }
                    }.disabled(busy)
                }
            }
            if entry.kind == .ride {
                Button("Estimate drive between From and To") { Task { await route() } }
                    .disabled(busy || entry["From"].isEmpty || entry["To"].isEmpty)
                Text("Sends both endpoints to Apple Maps. Review the estimated route before relying on travel times.").font(.caption)
            }
        }
    }

    private func results(_ terms:String) async throws -> [MKMapItem] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = terms
        let response = try await MKLocalSearch(request:request).start()
        return response.mapItems
    }
    private func search() async {
        busy = true; places = []; status = ""
        defer { busy = false }
        do {
            places = Array(try await results(subject+" near "+query).prefix(8))
            if places.isEmpty { status = "No places found." }
        } catch { status = error.localizedDescription }
    }
    private func weather(_ item:MKMapItem) async {
        busy = true
        defer { busy = false }
        do {
            let point = item.placemark.coordinate
            let report:Weather = try await api.post("/live/weather",body:["lat":point.latitude,"lon":point.longitude])
            let lines = (report.periods ?? []).prefix(3).map { $0.name + " • " + $0.detail }
            status = lines.isEmpty ? "Forecast unavailable." : ([item.name ?? "Weather",Date.now.formatted()] + lines).joined(separator:"\n")
        } catch { status = error.localizedDescription }
    }
    private func route() async {
        busy = true
        defer { busy = false }
        do {
            let from = entry["From"], to = entry["To"]
            guard let start = try await results(from).first, let end = try await results(to).first else { status = "Use more specific endpoints."; return }
            let request = MKDirections.Request()
            request.source = start; request.destination = end
            request.transportType = .automobile
            let response = try await MKDirections(request:request).calculate()
            guard let route = response.routes.first, entry["From"] == from, entry["To"] == to else { status = "Check endpoints and try again."; return }
            let miles = (route.distance/1609.344).rounded(.up)
            let minutes = (route.expectedTravelTime/60).rounded(.up)
            entry["Miles"] = String(Int(miles))
            entry["Minutes"] = String(Int(minutes))
            status = [start.placemark.title ?? from,end.placemark.title ?? to,route.name + " • \(Int(miles)) mi • \(Int(minutes)) min"].joined(separator:"\n")
        } catch { status = error.localizedDescription }
    }
}
