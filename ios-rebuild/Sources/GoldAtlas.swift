import SwiftUI
import SwiftData

private let amber = Atlas.accent

struct ToolOrbit: View {
    @Binding var active: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.dynamicTypeSize) private var type
    private let names = ["Plan", "Money", "Create", "Research", "Travel", "Calculate"]
    private let symbols = ["calendar", "banknote", "pencil.and.outline", "sparkle.magnifyingglass", "airplane", "function"]

    var body: some View {
        if type >= .xLarge { categories }
        else {
            ViewThatFits(in:.horizontal) {
                orbit.frame(minWidth:300)
                categories
            }
        }
    }

    private var categories: some View {
        Picker("Tool category",selection:$active) {
            Text("All tools").tag(nil as Int?)
            ForEach(names.indices,id:\.self) { i in
                Label(names[i],systemImage:symbols[i]).tag(Optional(i))
            }
        }.pickerStyle(.menu).padding()
    }

    private var orbit: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let xRadius = max(1, min(145, center.x - 40))
            let yRadius = center.y - 37
            ZStack {
                CompassPane(radius:24,refract:true).fridayLens()
                ForEach([0.68, 1.0, 1.18], id: \.self) { scale in
                    Ellipse().stroke(amber.opacity(scale == 1 ? 0.55 : 0.2), lineWidth: 0.6)
                        .frame(width: xRadius * 2 * CGFloat(scale), height: yRadius * 2 * CGFloat(scale))
                        .position(center)
                }
                Button { active = nil } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "safari").font(.title2)
                            .rotationEffect(.degrees(Double(active ?? 0) * 60))
                        Text("All tools").font(.caption.weight(.medium))
                    }
                    .frame(width: 82, height: 82)
                    .background(.thinMaterial, in: Circle())
                    .overlay(Circle().stroke(amber.opacity(0.6)))
                    .foregroundStyle(active == nil ? amber : .primary)
                }.accessibilityAddTraits(active == nil ? .isSelected : []).position(center)
                ForEach(names.indices, id: \.self) { i in
                    let angle = Double(i) * .pi / 3 - .pi / 2
                    Button { active = active == i ? nil : i } label: {
                        VStack(spacing: 3) {
                            Image(systemName: symbols[i]).font(.headline)
                                .frame(width: 40, height: 40)
                                .foregroundStyle(active == i ? Color.white : amber)
                                .background(active == i ? amber : Atlas.panel, in: Circle())
                                .overlay(Circle().stroke(amber.opacity(0.6)))
                                .shadow(color: amber.opacity(active == i ? 0.65 : 0.12), radius: 9)
                            Text(names[i]).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(.primary)
                        }.frame(width: 76)
                    }
                    .accessibilityAddTraits(active == i ? .isSelected : [])
                    .position(x: center.x + CGFloat(cos(angle)) * xRadius, y: center.y + CGFloat(sin(angle)) * yRadius)
                }
            }
            .buttonStyle(.plain)
            .animation(reduced || !motion ? nil : .easeInOut(duration: 0.25), value: active)
        }.frame(height: 274)
    }
}

struct MemoryMap: View {
    let items: [CompassMemory]
    let edit: (CompassMemory) -> Void
    @State private var selected: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.dynamicTypeSize) private var type
    private let points: [CGPoint] = [
        .init(x: 0.13, y: 0.55), .init(x: 0.25, y: 0.17), .init(x: 0.44, y: 0.42),
        .init(x: 0.34, y: 0.82), .init(x: 0.65, y: 0.73), .init(x: 0.71, y: 0.16),
        .init(x: 0.88, y: 0.47)
    ]
    private func keywords(_ memory: CompassMemory) -> Set<String> {
        let words = (memory.title + " " + memory.content).lowercased().split { !$0.isLetter }
        return Set(words.map(String.init).filter { $0.count > 3 && !["that","this","with","from","have","your","what"].contains($0) })
    }

    var body: some View {
        let chosen = items.first { $0.id == selected }
        let recent = Array(items.prefix(points.count))
        let nodes = chosen.map { item in
            recent.contains(where:{ $0.id == item.id }) ? recent : [item]+Array(recent.prefix(points.count-1))
        } ?? recent
        let active = nodes.firstIndex { $0.id == selected } ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Picker("Explore a memory",selection:$selected) {
                Text("Recent memories").tag(nil as UUID?)
                ForEach(items) { item in Text(item.title).tag(Optional(item.id)) }
            }
            Text("RECENT MEMORIES").font(.caption2.weight(.semibold)).tracking(2).foregroundStyle(amber)
            GeometryReader { geo in
                let locations = points.map { CGPoint(x: $0.x * geo.size.width, y: $0.y * geo.size.height) }
                let words = nodes.map(keywords)
                ZStack {
                    CompassPane(radius:24,refract:true).fridayLens()
                    Canvas { context, _ in
                        for i in nodes.indices {
                            for j in nodes.indices where j < i && !words[i].isDisjoint(with: words[j]) {
                                var line = Path()
                                line.move(to: locations[i])
                                line.addLine(to: locations[j])
                                context.stroke(line, with: .color(amber.opacity(i == active || j == active ? 0.95 : 0.28)), lineWidth: 1)
                            }
                        }
                    }.accessibilityHidden(true)
                    ForEach(nodes.indices, id: \.self) { i in
                        Button { selected = nodes[i].id } label: {
                            Image(systemName: "sparkle")
                                .font(.system(size: active == i ? 24 : 14))
                                .foregroundStyle(active == i ? Color.white : amber)
                                .shadow(color: amber, radius: 6)
                                .frame(width: 44, height: 44)
                                .overlay(Circle().stroke(amber.opacity(active == i ? 0.7 : 0)))
                                .contentShape(Circle())
                        }.buttonStyle(.plain)
                        .accessibilityLabel(nodes[i].title)
                        .accessibilityAddTraits(active == i ? .isSelected : [])
                        .position(locations[i])
                    }
                }.animation(reduced || !motion ? nil : .easeInOut(duration: 0.22), value: selected)
            }.frame(height: 174)
            if nodes.indices.contains(active) {
                Button { edit(nodes[active]) } label: {
                    Label(nodes[active].title, systemImage: "pencil").font(.headline).foregroundStyle(amber)
                }.buttonStyle(.plain)
                Text(nodes[active].content).lineLimit(type.isAccessibilitySize ? nil : 3)
                let words = keywords(nodes[active])
                let related = items.filter { $0.id != nodes[active].id && !keywords($0).isDisjoint(with:words) }
                if !related.isEmpty {
                    DisclosureGroup("Related memories • \(related.count)") {
                        ForEach(related.prefix(20)) { match in
                            Button(match.title) { selected = match.id }.buttonStyle(.borderless)
                        }
                    }
                }
                Text("Select a star to read it. Lines connect shared words.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 6)
    }
}

private struct StoredNote: Equatable {
    let id: UUID
    let title: String
    let content: String
    let created: Date
    let updated: Date

    init(_ item: CompassMemory) {
        id = item.id
        title = item.title
        content = item.content
        created = item.createdAt
        updated = item.updatedAt
    }
}

struct MemoryReview: View {
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @Environment(\.modelContext) private var context
    @State private var originals: [StoredNote] = []
    @State private var previous: [StoredNote] = []
    @State private var replacement: StoredNote?
    @State private var draft = ""
    @State private var confirm = false
    @State private var warning = ""

    private func topic(_ memory: CompassMemory) -> String {
        let statement = memory.content.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for field in ["preferred name","nickname","job title","employer","work schedule","home city","current city","training goal","preferred language","preferred response style"] {
            if statement.hasPrefix("my \(field) is ") || statement.hasPrefix("my \(field) are ") { return field }
        }
        if statement.hasPrefix("my favorite "), let end = statement.range(of: " is ") {
            return String(statement[..<end.lowerBound])
        }
        return memory.title.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    var body: some View {
        let grouped = Dictionary(grouping: memories, by: topic).filter { $0.value.count > 1 }
        CompassForm {
            if !originals.isEmpty {
                VStack(alignment:.leading) {
                    Label("\(originals.count) source memories",systemImage:"square.stack")
                    Text("Merged draft · \(draft.count) characters").monospacedDigit()
                }.padding().compassCard()
            }
            Text("Matching titles and preference topics can signal duplicates or conflicting notes. Review their text before combining them.")
            if !warning.isEmpty { Text(warning).foregroundStyle(.red) }
            if replacement != nil {
                Button("Undo last merge") { undo() }
                Text("Undo is available until you leave this screen or merge another group. Sync can bring back remote copies.").font(.caption)
            }
            if originals.isEmpty {
                if grouped.isEmpty { Text("No matching groups.").foregroundStyle(.secondary) }
                ForEach(grouped.keys.sorted(), id: \.self) { key in
                    Button {
                        originals = (grouped[key] ?? []).map(StoredNote.init)
                        draft = originals.map(\.content).joined(separator: "\n\n")
                        warning = ""
                    } label: {
                        LabeledContent(key.capitalized, value: "\(grouped[key]?.count ?? 0) notes")
                    }
                }
            } else {
                Section("Existing notes") {
                    ForEach(originals, id: \.id) { item in
                        VStack(alignment: .leading) {
                            Text(item.title).font(.headline)
                            Text(item.content)
                            Text(item.updated.formatted()).font(.caption).foregroundStyle(.secondary)
                            Button("Use only this text") { draft = item.content }.buttonStyle(.borderless)
                        }
                    }
                }
                Section("Merged text") {
                    TextField("Keep these details", text: $draft, axis: .vertical).lineLimit(3...12)
                    Text("Keeps the newest title and replaces all \(originals.count) notes with this text.").font(.caption)
                    Button("Review merge") { confirm = true }
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Cancel") { originals = []; warning = "" }
                }
            }
        }
        .pageIdentity("MemoryReview").navigationTitle("Memory review")
        .confirmationDialog("Replace \(originals.count) local notes with one?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Merge notes", role: .destructive) { merge() }
        }
    }

    private func merge() {
        let rows = originals.compactMap { old in memories.first { $0.id == old.id } }
        guard rows.count > 1, rows.map(StoredNote.init) == originals, let kept = rows.first else {
            warning = "Records changed. Cancel and review again."
            return
        }
        kept.content = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        kept.updatedAt = Date()
        for row in rows.dropFirst() { context.delete(row) }
        do {
            try context.save()
            previous = originals
            replacement = StoredNote(kept)
            originals = []
            warning = ""
        } catch { context.rollback(); warning = error.localizedDescription }
    }

    private func undo() {
        guard let snapshot = replacement, let first = previous.first,
              let current = memories.first(where: { $0.id == snapshot.id }), StoredNote(current) == snapshot,
              !previous.dropFirst().contains(where: { old in memories.contains { $0.id == old.id } }) else {
            warning = "Records changed after merging. Undo would overwrite newer data."
            return
        }
        current.content = first.content
        current.updatedAt = Date()
        for old in previous.dropFirst() {
            context.insert(CompassMemory(id: old.id, title: old.title, content: old.content, createdAt: old.created, updatedAt: old.updated))
        }
        do {
            try context.save()
            replacement = nil
            previous = []
            warning = ""
        } catch { context.rollback(); warning = error.localizedDescription }
    }
}
