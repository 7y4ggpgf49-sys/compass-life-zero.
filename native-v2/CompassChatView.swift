import SwiftUI
import SwiftData
import UIKit
import PDFKit
import UniformTypeIdentifiers
import Vision
import Speech
import ImageIO

struct CompassChatView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @AppStorage("compass.native.ai.endpoint") private var endpoint = "https://api.openai.com"
    @AppStorage("compass.native.ai.model") private var model = "gpt-4o-mini"
    @StateObject private var client = CompassAIClient()
    @State private var draft = ""
    @State private var searchText = ""
    @State private var sendOnline = false
    @State private var showApproval = false
    @State private var roleFilter = "All"
    @State private var newestFirst = false
    @State private var confirmDeleteAll = false
    @State private var pendingMessageDelete: CompassEntry?
    @State private var deletionStatus = ""
    @State private var importingAttachment = false
    @State private var attachmentText = ""
    @State private var attachmentName = ""
    @State private var messageFolder = "Personal"
    @State private var folderFilter = "All"
    @AppStorage("compass.native.chat.draft") private var recoveredDraft = ""

    private var messages: [CompassEntry] {
        all.filter { $0.moduleID == "chat" }.sorted { $0.createdAt < $1.createdAt }
    }

    private var filteredMessages: [CompassEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = messages.filter { item in
            let textMatches = query.isEmpty ||
                item.title.localizedCaseInsensitiveContains(query) ||
                item.details.localizedCaseInsensitiveContains(query) ||
                item.category.localizedCaseInsensitiveContains(query)
            let roleMatches = roleFilter == "All" || item.title == roleFilter
            let folderMatches = folderFilter == "All" || folderName(for: item) == folderFilter
            return textMatches && roleMatches && folderMatches
        }
        return newestFirst ? matched.sorted { $0.createdAt > $1.createdAt } :
            matched.sorted { $0.createdAt < $1.createdAt }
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
                    HStack {
                        ShareLink(item: conversationExport) {
                            Label("Export conversation", systemImage: "square.and.arrow.up")
                        }
                        Spacer()
                        Button {
                            importingAttachment = true
                        } label: {
                            Label("Attach file", systemImage: "paperclip")
                        }
                    }
                    Text(client.status).font(.caption).foregroundStyle(.secondary)
                    TextField("Search saved conversations", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Folder", selection: $folderFilter) {
                        Text("All folders").tag("All")
                        ForEach(["Personal", "Work", "Projects", "Research"], id: \.self) { Text($0) }
                        Text("Unsorted").tag("Unsorted")
                    }
                    Picker("Save new messages in", selection: $messageFolder) {
                        ForEach(["Personal", "Work", "Projects", "Research"], id: \.self) { Text($0) }
                    }
                    Picker("Role", selection: $roleFilter) {
                        Text("All").tag("All")
                        Text("You").tag("You")
                        Text("Compass AI").tag("Compass AI")
                    }.pickerStyle(.segmented)
                    Toggle("Newest first", isOn: $newestFirst)
                    HStack {
                        Text("\(filteredMessages.count) matching messages")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        if !searchText.isEmpty || roleFilter != "All" || folderFilter != "All" {
                            Button("Clear filters") { searchText = ""; roleFilter = "All"; folderFilter = "All" }
                                .font(.caption)
                        }
                    }
                    if !client.answer.isEmpty {
                        Text(client.answer).textSelection(.enabled)
                    }
                }
                Section {
                    Button("Delete all saved messages", role: .destructive) {
                        confirmDeleteAll = true
                    }
                    .disabled(messages.isEmpty)
                }
                Section("Conversation history") {
                    if !deletionStatus.isEmpty {
                        Text(deletionStatus).font(.footnote)
                            .foregroundStyle(deletionStatus.contains("could not") ? .red : .secondary)
                    }
                    if filteredMessages.isEmpty {
                        ContentUnavailableView(
                            searchText.isEmpty && folderFilter == "All" && roleFilter == "All" ? "No messages yet" : "No matching messages",
                            systemImage: "bubble.left.and.bubble.right",
                            description: Text(searchText.isEmpty
                                ? "Messages imported from a supported legacy backup and new local messages appear here."
                                : "Try another word or clear the search.")
                        )
                    }
                    ForEach(filteredMessages) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(item.title).font(.headline)
                                Spacer()
                                Text(item.createdAt, style: .date).font(.caption2).foregroundStyle(.tertiary)
                            }
                            Text(item.details).textSelection(.enabled)
                            HStack {
                                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                Text("·")
                                Text(folderName(for: item))
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = item.details
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                ShareLink(item: item.details) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                            }
                            .font(.caption2).foregroundStyle(.tertiary)
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { pendingMessageDelete = item }
                        }
                    }
                }
            }
            VStack(spacing: 10) {
                Toggle("Send this message to online AI", isOn: $sendOnline)
                    .font(.footnote)
                if !attachmentName.isEmpty {
                    HStack {
                        Label(attachmentName, systemImage: "doc.text")
                            .font(.caption).lineLimit(1)
                        Spacer()
                        Button("Remove") { attachmentName = ""; attachmentText = "" }
                            .font(.caption).foregroundStyle(.red)
                    }
                    DisclosureGroup("Preview extracted attachment text") {
                        Text(String(attachmentText.prefix(2500)))
                            .font(.caption).textSelection(.enabled)
                    }
                }
                TextField("Message Compass…", text: $draft, axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button { saveLocalMessage() } label: {
                        Label("Save locally", systemImage: "tray.and.arrow.down")
                    }
                    .disabled(cleanDraft.isEmpty && attachmentText.isEmpty)
                    Spacer()
                    if client.busy {
                        Button("Cancel request", role: .destructive) { client.cancel() }
                    } else {
                        Button { showApproval = true } label: {
                            Label(sendOnline ? "Review & send" : "Save message", systemImage: "paperplane")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(cleanDraft.isEmpty && attachmentText.isEmpty)
                    }
                }
            }
            .padding()
            .background(.bar)
        }
        .navigationTitle("Chat")
        .onAppear {
            if draft.isEmpty { draft = recoveredDraft }
        }
        .onChange(of: draft) { _, value in
            recoveredDraft = String(value.prefix(12000))
            if value.count > 12000 { draft = String(value.prefix(12000)) }
        }
        .onChange(of: searchText) { _, value in
            if value.count > 160 { searchText = String(value.prefix(160)) }
        }
        .fileImporter(isPresented: $importingAttachment,
                      allowedContentTypes: [.plainText, .pdf, .image, .audio],
                      allowsMultipleSelection: false) { result in
            Task { await loadAttachment(result) }
        }
        .confirmationDialog("Delete all saved messages?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all messages", role: .destructive) {
                do {
                    try CompassDeletionService.delete(messages, from: context)
                    deletionStatus = "Saved messages deleted."
                } catch {
                    deletionStatus = "Messages could not be deleted. Saved copies were retained."
                }
                searchText = ""
                roleFilter = "All"
                folderFilter = "All"
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes every locally saved chat message from this iPhone.")
        }
        .confirmationDialog("Delete this saved message?", isPresented: Binding(
            get: { pendingMessageDelete != nil },
            set: { if !$0 { pendingMessageDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete message", role: .destructive) {
                if let item = pendingMessageDelete {
                    do {
                        try CompassDeletionService.delete([item], from: context)
                        deletionStatus = "Message deleted."
                    } catch {
                        deletionStatus = "Message could not be deleted. The saved copy was retained."
                    }
                }
                pendingMessageDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingMessageDelete = nil }
        } message: {
            Text("This permanently removes the selected message from this iPhone.")
        }
        .confirmationDialog("Approve this online AI request?", isPresented: $showApproval, titleVisibility: .visible) {
            if sendOnline {
                Button("Send only this message") {
                    let approved = approvedMessage
                    draft = ""
                    Task { await sendApproved(approved) }
                }
            } else {
                Button("Save locally") { saveLocalMessage() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(sendOnline
                 ? "The exact message and the locally extracted text from \(attachmentName.isEmpty ? "no attachment" : attachmentName) will be sent to \(endpoint) using model \(model). No other chat history, saved memory, files, Health or Money data will be attached."
                 : "This message will stay on this iPhone and will not be sent online.")
        }
    }

    private func folderName(for item: CompassEntry) -> String {
        guard item.category.hasPrefix("ChatFolder:") else { return "Unsorted" }
        return String(item.category.dropFirst("ChatFolder:".count))
    }

    private var cleanDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var approvedMessage: String {
        guard !attachmentText.isEmpty else { return cleanDraft }
        return [cleanDraft, "Attached file: \(attachmentName)", attachmentText]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private var conversationExport: String {
        messages.map { "[\($0.createdAt.formatted(date: .abbreviated, time: .shortened))] \($0.title)\n\($0.details)" }
            .joined(separator: "\n\n---\n\n")
    }

    @MainActor
    private func loadAttachment(_ result: Result<[URL], Error>) async {
        do {
            guard let url = try result.get().first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard data.count <= 5_000_000 else {
                client.status = "Attachment exceeds the 5 MB limit."
                return
            }
            let extracted: String
            if url.pathExtension.lowercased() == "pdf" {
                guard let pdf = PDFDocument(data: data) else {
                    client.status = "Compass could not read this PDF."
                    return
                }
                extracted = (0..<min(pdf.pageCount, 40)).compactMap {
                    pdf.page(at: $0)?.string
                }.joined(separator: "\n")
            } else if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                    client.status = "Compass could not read this image."
                    return
                }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                try VNImageRequestHandler(cgImage: image).perform([request])
                extracted = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    .joined(separator: "\n")
            } else if UTType(filenameExtension: url.pathExtension)?.conforms(to: .audio) == true {
                extracted = try await transcribeAudio(at: url)
            } else {
                guard let value = String(data: data, encoding: .utf8) else {
                    client.status = "Text attachment must use UTF-8 encoding."
                    return
                }
                extracted = value
            }
            guard !extracted.isEmpty, extracted.count <= 100_000 else {
                client.status = "Attachment has no readable text or exceeds the 100,000 character extraction limit."
                return
            }
            attachmentName = String(url.lastPathComponent.prefix(120))
            attachmentText = extracted
            client.status = "Attachment loaded locally. Nothing has been sent."
        } catch {
            client.status = "Attachment import failed or was cancelled."
        }
    }

    private func transcribeAudio(at url: URL) async throws -> String {
        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard authorization == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale.current),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw NSError(domain: "CompassSpeechAttachment", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "On-device speech recognition is unavailable. Audio was not sent to an online speech service."])
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.requiresOnDeviceRecognition = true
        return try await withCheckedThrowingContinuation { continuation in
            var completed = false
            let task = recognizer.recognitionTask(with: request) { result, error in
                guard !completed else { return }
                if let error {
                    completed = true
                    continuation.resume(throwing: error)
                } else if let result, result.isFinal {
                    completed = true
                    let text = result.bestTranscription.formattedString
                    if text.count <= 100_000 {
                        continuation.resume(returning: text)
                    } else {
                        continuation.resume(throwing: NSError(domain: "CompassSpeechAttachment", code: 2))
                    }
                }
            }
            _ = task
        }
    }

    private func saveLocalMessage() {
        let value = approvedMessage
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        context.insert(CompassEntry(moduleID: "chat", title: "You", details: value, category: "ChatFolder:\(messageFolder)"))
        CompassNativeHaptics.success()
        draft = ""
        recoveredDraft = ""
        attachmentName = ""
        attachmentText = ""
    }

    @MainActor
    private func sendApproved(_ prompt: String) async {
        context.insert(CompassEntry(moduleID: "chat", title: "You", details: prompt, category: "ChatFolder:\(messageFolder)"))
        await client.send(prompt: prompt, endpoint: endpoint, model: model)
        attachmentName = ""
        attachmentText = ""
        if client.status.hasPrefix("Response received"), !client.answer.isEmpty {
            context.insert(CompassEntry(moduleID: "chat", title: "Compass AI", details: client.answer, category: "ChatFolder:\(messageFolder)"))
            CompassNativeHaptics.success()
        }
    }
}
