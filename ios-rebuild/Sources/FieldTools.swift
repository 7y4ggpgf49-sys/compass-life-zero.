import SwiftUI
import SwiftData
import UIKit

struct FieldCamera: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.cameraCaptureMode = .photo
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void
        init(_ finish: @escaping (UIImage?) -> Void) { self.finish = finish }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }
    }
}

struct PackingTool: View {
    @Environment(\.modelContext) private var db
    @Query private var projects: [CompassProject]
    @State private var destination = ""
    @State private var date = Date()
    @State private var kit = false
    @State private var additions = ""
    @State private var message = ""
    private var list: [String] {
        var items = ["ID and travel documents","Tickets and reservations","Phone and charger","Toiletries","Clothes and footwear","Emergency contacts"]
        if kit { items += ["Camera body and lenses","Batteries and charger","Memory cards","Tripod","Lens cloth","Backup storage"] }
        for line in additions.split(whereSeparator: { $0.isNewline }) {
            let text = String(line).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty && !items.contains(text) { items.append(text) }
        }
        return items
    }
    var body: some View {
        CompassForm {
            TextField("Trip name", text: $destination).guideField("Trip name",empty:destination.isEmpty)
            DatePicker("Departure", selection: $date)
            Toggle("Include photography kit", isOn: $kit)
            TextField("Extra items, one per line", text: $additions, axis: .vertical)
            Section("Packing list") {
                ForEach(list, id: \.self) { Text($0) }
                Button("Save checklist in Projects") {
                    let name = "Pack • " + destination.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !projects.contains(where: { $0.title == name }) else { message = "This trip already exists."; return }
                    let project = CompassProject(title: name, shoot: false, scheduled: date)
                    project.steps = list
                    db.insert(project)
                    do { try db.save(); message = "Saved. Open Projects to check off items." }
                    catch { db.rollback(); message = error.localizedDescription }
                }.disabled(destination.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || list.count > 100)
                Text(message)
                NavigationLink("Projects") { ProjectDesk() }
                ShareLink(item: list.map { "☐ " + $0 }.joined(separator: "\n"))
            }
        }.pageIdentity("PackingTool").navigationTitle("Packing list")
    }
}

struct FlightClock: View {
    @State private var departure = Date()
    @State private var origin = TimeZone.current.identifier
    @State private var destination = "Europe/Dublin"
    @State private var hours = 6
    @State private var minutes = 0
    private func zonePicker(_ label: String, _ selection: Binding<String>) -> some View {
        Picker(label, selection: selection) {
            ForEach(TimeZone.knownTimeZoneIdentifiers.sorted(), id: \.self) { zone in Text(zone).tag(zone) }
        }
    }
    var body: some View {
        CompassForm {
            zonePicker("Origin", $origin)
            DatePicker("Departure at origin", selection: $departure)
                .environment(\.timeZone, TimeZone(identifier: origin) ?? .current)
            zonePicker("Destination", $destination)
            Stepper("\(hours) hours", value: $hours, in: 0...100)
            Stepper("\(minutes) minutes", value: $minutes, in: 0...59)
            let arrival = departure.addingTimeInterval(Double(hours * 3600 + minutes * 60))
            Section("Destination local arrival") {
                Text(arrival, style: .date)
                Text(arrival, style: .time).font(.largeTitle.bold())
                Text(destination)
            }.environment(\.timeZone, TimeZone(identifier: destination) ?? .current)
            Text("Select the origin first. Changing the zone preserves the same instant. Include layovers in elapsed time.")
        }.pageIdentity("FlightClock").navigationTitle("Arrival calculator")
    }
}
