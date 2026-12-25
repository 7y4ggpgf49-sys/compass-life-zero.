import SwiftUI
import SwiftData

struct CompassChatView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @AppStorage("compass.native.ai.endpoint") private var endpoint = "https://api.openai.com"
    @AppStorage("compass.native.ai.model") private var model = "gpt-4o-mini"
    @StateObject private var client = CompassAIClient()
    @State private var draft = ""
    @State private var sendOnline = false
    @State private var showApproval = false
    @State private var includeContext = false

    private var messages: [CompassEntry] {
        all.filter { $0.moduleID == "chat" }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    HStack {
                        Label("Local conversation", systemImage: "iphone")
                        Spacer()
                        Text("\(messages.count) saved").foregroundStyle(.secondary)
                    }
                    Text(client.status).font(.caption).foregroundStyle(.secondary)
                    if !client.answer.isEmpty {
                        Text(client.answer).textSelection(.enabled)
                    }
                }
                ForEach(messages) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(item.title).font(.headline)
                            Spacer()
                            Text(item.createdAt, style: .time).font(.caption2).foregroundStyle(.tertiary)
                        }
                        Text(item.details).textSelection(.enabled)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { context.delete(item) }
                    }
                }
            }
            VStack(spacing: 10) {
                Toggle("Send this message to online AI", isOn: $sendOnline)
                    .font(.footnote)
                TextField("Message Compass…", text: $draft, axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button {
                        saveLocalMessage()
                    } label: {
                        Label("Save locally", systemImage: "tray.and.arrow.down")
                    }
                    .disabled(cleanDraft.isEmpty)
                    Spacer()
                    Button {
                        showApproval = true
                    } label: {
                        Label(sendOnline ? "Review & send" : "Save message", systemImage: "paperplane")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(cleanDraft.isEmpty || client.busy)
                }
            }
            .padding()
            .background(.bar)
        }
        .navigationTitle("Chat")
        .confirmationDialog("Approve this online AI request?", isPresented: $showApproval, titleVisibility: .visible) {
            if sendOnline {
                Button("Send only this message") {
                    let approved = cleanDraft
                    draft = ""
                    Task { await sendApproved(approved) }
                }
            } else {
                Button("Save locally") { saveLocalMessage() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(sendOnline
                 ? "The exact message shown in the composer will be sent to \(endpoint) using model \(model). No chat history, saved memory, files, Health or Money records will be attached."
                 : "This message will stay on this iPhone and will not be sent online.")
        }
    }

    private var cleanDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func saveLocalMessage() {
        let value = cleanDraft
        guard !value.isEmpty else { return }
        context.insert(CompassEntry(moduleID: "chat", title: "You", details: value, category: "Local message"))
        draft = ""
    }

    @MainActor
    private func sendApproved(_ prompt: String) async {
        context.insert(CompassEntry(moduleID: "chat", title: "You", details: prompt, category: "Sent to approved provider"))
        await client.send(prompt: prompt, endpoint: endpoint, model: model)
        if client.status.hasPrefix("Response received"), !client.answer.isEmpty {
            context.insert(CompassEntry(moduleID: "chat", title: "Compass AI", details: client.answer, category: "Provider response"))
        }
    }
}
