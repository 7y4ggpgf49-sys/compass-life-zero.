import SwiftUI
import SwiftData
import MessageUI

struct CompassTextMessageComposerView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var phone = ""
    @State private var message = ""
    @State private var showingComposer = false
    @State private var status = "Messages are not sent until you review and tap Send in the system composer."

    private var cleanPhone: String { phone.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanMessage: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validPhone: Bool {
        let digits = cleanPhone.filter(\.isNumber)
        return digits.count >= 7 && digits.count <= 15 &&
            cleanPhone.allSatisfy { $0.isNumber || "+()- .".contains($0) }
    }
    private var drafts: [CompassEntry] {
        all.filter { $0.moduleID == "communications" && $0.category == "Message draft" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        List {
            Section("New text message") {
                TextField("Phone number", text: $phone)
                    .keyboardType(.phonePad)
                TextField("Message", text: $message, axis: .vertical).lineLimit(4...9)
                Button("Save message draft") { saveDraft() }
                    .disabled(!validPhone || cleanMessage.isEmpty || cleanMessage.count > 1600)
                Button {
                    guard MFMessageComposeViewController.canSendText() else {
                        status = "Text messaging is unavailable on this device. Save the draft or use your carrier's messaging app."
                        return
                    }
                    showingComposer = true
                } label: {
                    Label("Review in Messages", systemImage: "message")
                }
                .disabled(!validPhone || cleanMessage.isEmpty || cleanMessage.count > 1600)
            }
            Section("Saved drafts") {
                if drafts.isEmpty { Text("No saved message drafts.").foregroundStyle(.secondary) }
                ForEach(drafts.prefix(20)) { draft in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.title).font(.headline)
                        Text(String(draft.details.prefix(240))).font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([draft], from: context) } }
                }
            }
            Section("Consent") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Text("Compass opens the iOS message composer with the number and message you entered. You review the recipient and content, then press Send. Compass does not send texts silently or access your message history.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Text messages")
        .sheet(isPresented: $showingComposer) {
            CompassSMSComposer(isPresented: $showingComposer, recipient: cleanPhone, message: cleanMessage) { result in
                switch result {
                case .sent:
                    status = "The system composer reported the message as sent."
                    context.insert(CompassEntry(moduleID: "communications", title: "Text send reported",
                                                details: "Recipient: \(cleanPhone)", category: "External action"))
                case .cancelled: status = "Message composition cancelled. No message was sent."
                case .failed: status = "The system composer could not send the message."
                case .saved:
                    status = "Message saved by the system composer."
                    context.insert(CompassEntry(moduleID: "communications", title: "Text draft saved in Messages",
                                                details: "Recipient: \(cleanPhone)", category: "External action"))
                @unknown default: status = "Message composer closed."
                }
            }
        }
    }

    private func saveDraft() {
        guard validPhone, !cleanMessage.isEmpty, cleanMessage.count <= 1600 else { return }
        context.insert(CompassEntry(moduleID: "communications", title: cleanPhone,
                                    details: cleanMessage, category: "Message draft"))
        CompassNativeHaptics.success()
        status = "Text message draft saved locally. Nothing was sent."
        message = ""
    }
}

private struct CompassSMSComposer: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let recipient: String
    let message: String
    let onResult: (MessageComposeResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.recipients = [recipient]
        composer.body = message
        composer.messageComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) { }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        private let parent: CompassSMSComposer
        init(parent: CompassSMSComposer) { self.parent = parent }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            parent.isPresented = false
            parent.onResult(result)
        }
    }
}
