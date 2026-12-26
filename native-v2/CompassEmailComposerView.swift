import SwiftUI
import SwiftData
import MessageUI

struct CompassEmailComposerView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var recipient = ""
    @State private var subject = ""
    @State private var message = ""
    @State private var showingComposer = false
    @State private var status = "Drafts stay on this iPhone. Sending requires the Apple Mail composer and your final tap."

    private var cleanRecipient: String { recipient.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanSubject: String { subject.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanMessage: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validRecipient: Bool {
        cleanRecipient.count <= 254 && cleanRecipient.contains("@") &&
        !cleanRecipient.contains(where: { $0.isWhitespace }) &&
        cleanRecipient.split(separator: "@").count == 2
    }
    private var drafts: [CompassEntry] {
        all.filter { $0.moduleID == "communications" && $0.category == "Email draft" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        List {
            Section("New email") {
                TextField("Recipient email address", text: $recipient)
                    .textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled()
                TextField("Subject", text: $subject)
                TextField("Message", text: $message, axis: .vertical).lineLimit(5...12)
                Button("Save draft on this iPhone") { saveDraft() }
                    .disabled(!validRecipient || cleanSubject.isEmpty || cleanMessage.isEmpty)
                Button {
                    guard MFMailComposeViewController.canSendMail() else {
                        status = "Apple Mail is not configured for sending on this iPhone. Save the draft or configure a Mail account."
                        return
                    }
                    showingComposer = true
                } label: {
                    Label("Review in Apple Mail", systemImage: "envelope")
                }
                .disabled(!validRecipient || cleanSubject.isEmpty || cleanMessage.isEmpty)
            }
            Section("Saved drafts") {
                if drafts.isEmpty {
                    Text("No saved email drafts.").foregroundStyle(.secondary)
                }
                ForEach(drafts.prefix(20)) { draft in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(draft.title).font(.headline)
                        Text(String(draft.details.prefix(240))).font(.caption).foregroundStyle(.secondary)
                        Text(draft.updatedAt, style: .date).font(.caption2).foregroundStyle(.tertiary)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { try? CompassDeletionService.delete([draft], from: context) }
                    }
                }
            }
            Section("Status and consent") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Text("Compass prepares a message only after you tap Review in Apple Mail. Apple Mail displays the recipient, subject and body. You must press Send there. Compass does not send email silently or store your mail password.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Email drafts")
        .sheet(isPresented: $showingComposer) {
            CompassMailComposer(
                isPresented: $showingComposer,
                recipient: cleanRecipient,
                subject: cleanSubject,
                message: cleanMessage
            ) { result in
                switch result {
                case .sent:
                    status = "Apple Mail reported the message as sent."
                    context.insert(CompassEntry(moduleID: "communications", title: "Email send reported",
                                                details: "Recipient: \(cleanRecipient)\nSubject: \(cleanSubject)", category: "External action"))
                case .saved:
                    status = "Apple Mail saved the message as a draft."
                    context.insert(CompassEntry(moduleID: "communications", title: "Email draft saved in Mail",
                                                details: "Recipient: \(cleanRecipient)\nSubject: \(cleanSubject)", category: "External action"))
                case .cancelled: status = "Email composition cancelled. No message was sent."
                case .failed: status = "Apple Mail could not send the message."
                }
            }
        }
    }

    private func saveDraft() {
        guard validRecipient, !cleanSubject.isEmpty, !cleanMessage.isEmpty,
              cleanSubject.count <= 200, cleanMessage.count <= 20_000 else { return }
        context.insert(CompassEntry(moduleID: "communications", title: cleanSubject,
                                    details: "To: \(cleanRecipient)\n\n\(cleanMessage)",
                                    category: "Email draft"))
        CompassNativeHaptics.success()
        status = "Email draft saved locally. No message was sent."
        message = ""
    }
}

private struct CompassMailComposer: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let recipient: String
    let subject: String
    let message: String
    let onResult: (MFMailComposeResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.setToRecipients([recipient])
        composer.setSubject(subject)
        composer.setMessageBody(message, isHTML: false)
        composer.mailComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) { }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let parent: CompassMailComposer
        init(parent: CompassMailComposer) { self.parent = parent }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            parent.isPresented = false
            parent.onResult(error == nil ? result : .failed)
        }
    }
}
