import SwiftData
import SwiftUI

@Model final class CompassProject {
    var title: String
    var shoot: Bool
    var scheduled: Date
    var steps: [String]
    var done: [String]
    var quarters: Int
    var rate: Int
    var costs: Int
    var markup: Int

    init(title: String, shoot: Bool, scheduled: Date) {
        self.title = title
        self.shoot = shoot
        self.scheduled = scheduled
        steps = []
        done = []
        quarters = 8
        rate = 0
        costs = 0
        markup = 0
    }
}

struct ProjectDesk: View {
    @Query(sort: \CompassProject.scheduled) private var projects: [CompassProject]
    @Environment(\.modelContext) private var db
    @State private var title = ""
    @State private var shoot = false
    @State private var scheduled = Date()
    @AppStorage("projects.segment") private var lane = 0
    @State private var deleting: CompassProject?
    @State private var error = ""

    var body: some View {
        CompassList {
            Section("New project") {
                Picker("Project type", selection: $shoot) {
                    Text("Milestones").tag(false)
                    Text("Photo shoot").tag(true)
                }.pickerStyle(.segmented)
                LifeFill(field:"project",target:$title)
                TextField("Project name", text: $title).guideField("Project name",empty:title.isEmpty)
                DatePicker(shoot ? "Shoot" : "Deadline", selection: $scheduled)
                Button("Create project") {
                    db.insert(CompassProject(title: title.trimmingCharacters(in: .whitespacesAndNewlines), shoot: shoot, scheduled: scheduled))
                    do { try db.save(); title = ""; error = "" } catch { db.rollback(); self.error = error.localizedDescription }
                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            Picker("Project board",selection:$lane) {
                Text("All").tag(0)
                Text("Shoots").tag(1)
                Text("Milestones").tag(2)
            }.pickerStyle(.segmented)
            if projects.isEmpty { ContentUnavailableView("Plan a first project",systemImage:"flag.checkered") }
            ForEach(projects.filter { lane == 0 || $0.shoot == (lane == 1) }) { project in
                NavigationLink {
                    ProjectDetail(project: project)
                } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        Label(project.title, systemImage: project.shoot ? "camera.aperture" : "flag.checkered").fridayLens()
                            .font(.title3.weight(.semibold)).foregroundStyle(Atlas.metal)
                        Text(project.scheduled.formatted()).font(.caption).fridayLens(.deadline)
                        ProgressView(value: Double(project.done.count), total: Double(max(1, project.steps.count)))
                        Text("\(project.done.count)/\(project.steps.count) " + (project.shoot ? "shots" : "milestones")).font(.caption).fridayLens()
                        if let next = project.steps.first(where: { !project.done.contains($0) }) {
                            Text("Next • " + next).font(.subheadline).fridayLens()
                        }
                    }.padding(.vertical, 12)
                }.swipeActions { Button("Delete", role: .destructive) { deleting = project } }
            }
            NavigationLink("Project journal") { DailyBook(category: "Projects") }
        }.pageIdentity("ProjectDesk").navigationTitle("Projects").tint(Atlas.accent)
        .alert("Delete project and checklist?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
            Button("Delete", role: .destructive) {
                db.delete(item)
                do { try db.save() } catch { db.rollback(); self.error = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct ProjectDetail: View {
    @Bindable var project: CompassProject
    @Environment(\.modelContext) private var db
    @Query private var tasks: [CompassTask]
    @State private var step = ""
    @State private var rate = ""
    @State private var extras = ""
    @State private var status = ""

    private func dollars(_ n: Int) -> String { (Decimal(n) / 100).formatted(.currency(code: "USD")) }
    private func cents(_ text: String) -> Int? {
        let clean = text.replacingOccurrences(of: ",", with: ".")
        guard clean.range(of: #"^[0-9]{1,7}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX")), value <= 1_000_000 else { return nil }
        return NSDecimalNumber(decimal: value * 100).intValue
    }

    private var estimate: String? {
        guard let hourly = cents(rate), let expenses = cents(extras) else { return nil }
        let labor = (project.quarters * hourly + 2) / 4
        let fee = ((labor + expenses) * project.markup + 50) / 100
        let total = labor + expenses + fee
        guard total <= 100_000_000 else { return nil }
        return """
        Labor · \(Double(project.quarters) / 4) h at \(dollars(hourly))/h = \(dollars(labor))
        Expenses · \(dollars(expenses))
        Markup · \(dollars(fee))
        Estimate · \(dollars(total)) before tax
        """
    }

    private var report: String {
        var rows = [project.title, project.scheduled.formatted()]
        if project.shoot, let estimate { rows.append(estimate) }
        rows += project.steps.map { (project.done.contains($0) ? "[x] " : "[ ] ") + $0 }
        return rows.joined(separator: "\n")
    }

    var body: some View {
        CompassForm {
            if !project.steps.isEmpty {
                VStack(alignment:.leading,spacing:10) {
                    ProgressView(value:Double(project.done.count),total:Double(project.steps.count)) {
                        Text("\(project.done.count) of \(project.steps.count) complete")
                    }
                    if let next = project.steps.first(where:{ !project.done.contains($0) }) {
                        Label(next,systemImage:project.shoot ? "camera" : "arrow.right.circle").font(.headline)
                    } else { Label("All steps finished",systemImage:"checkmark.circle") }
                }.padding().compassCard().fridayLens()
            }
            Section {
                TextField("Project name", text: $project.title)
                DatePicker(project.shoot ? "Shoot" : "Deadline", selection: $project.scheduled)
                if !status.isEmpty { Text(status).font(.caption) }
            }
            Section(project.shoot ? "Shot list" : "Milestones") {
                TextField(project.shoot ? "New shot" : "Next milestone", text: $step)
                Button("Add to checklist") {
                    let label = step.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !label.isEmpty, !project.steps.contains(where: { $0.localizedCaseInsensitiveCompare(label) == .orderedSame }) else {
                        status = "Enter a distinct checklist item."; return
                    }
                    project.steps.append(label)
                    save("Added to checklist.")
                    step = ""
                }
                ForEach(project.steps, id: \.self) { item in
                    let done = project.done.contains(item)
                    Button {
                        if done { project.done.removeAll { $0 == item } }
                        else { project.done.append(item) }
                        save("Checklist saved.")
                    } label: { Label(item, systemImage: done ? "checkmark.circle.fill" : "circle") }
                    .swipeActions {
                        Button("Remove", role: .destructive) {
                            project.steps.removeAll { $0 == item }
                            project.done.removeAll { $0 == item }
                            save("Item removed.")
                        }
                    }
                }
                if let next = project.steps.first(where: { !project.done.contains($0) }) {
                    Button("Add next item to Tasks") {
                        let name = project.title + " · " + next
                        guard !tasks.contains(where: { !$0.isComplete && $0.title == name }) else {
                            status = "Already in Tasks."; return
                        }
                        db.insert(CompassTask(title: name, dueDate: project.scheduled))
                        save("Added a separate task for the project date.")
                    }
                }
            }
            if project.shoot { quote }
            ShareLink(item: report) { Label("Share project summary", systemImage: "square.and.arrow.up") }
                .disabled(project.shoot && estimate == nil)
        }.pageIdentity("ProjectDetail").navigationTitle(project.shoot ? "Shoot plan" : "Milestones").tint(Atlas.accent)
        .onAppear {
            rate = NSDecimalNumber(decimal: Decimal(project.rate) / 100).stringValue
            extras = NSDecimalNumber(decimal: Decimal(project.costs) / 100).stringValue
        }
    }

    private var quote: some View {
        Section("Photography estimate") {
            let hours = String(format: "%.2f", Double(project.quarters) / 4)
            Stepper(hours + " hours", value: $project.quarters, in: 0...960)
            TextField("Hourly USD rate", text: $rate).keyboardType(.decimalPad)
            TextField("Other expenses in USD", text: $extras).guideField("Other expenses in USD",empty:extras.isEmpty).keyboardType(.decimalPad)
            Stepper("Markup \(project.markup)%", value: $project.markup, in: 0...100)
            Text(estimate ?? "Enter nonnegative amounts and keep the total at or below $1 million.").foregroundStyle(Atlas.accent)
            Button("Save rate and expenses") {
                guard let hourly = cents(rate), let amount = cents(extras) else { return }
                project.rate = hourly
                project.costs = amount
                save("Rates saved.")
            }.disabled(estimate == nil)
        }
    }

    private func save(_ message: String) {
        do { try db.save(); status = message } catch { db.rollback(); status = error.localizedDescription }
    }
}
