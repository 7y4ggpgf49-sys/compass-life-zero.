import SwiftUI
import SwiftData
import MessageUI
import ContactsUI
import Contacts

private enum MessageChannel: String, Identifiable, CaseIterable {
    case text = "Messages"
    case email = "Mail"
    var id: String { rawValue }

    @MainActor var available: Bool {
        switch self {
        case .text: return MFMessageComposeViewController.canSendText()
        case .email: return MFMailComposeViewController.canSendMail()
        }
    }
}

private struct MessageTemplate: Identifiable {
    let subject: String
    let text: String
    var id: String { subject }

    static let examples = [
        MessageTemplate(subject: "Meeting confirmation", text: "Hi, are we still on for our meeting tomorrow? Please let me know if the time needs to change."),
        MessageTemplate(subject: "Following up", text: "Hi, I wanted to follow up on our last conversation. Do you have an update or a next step for me?"),
        MessageTemplate(subject: "Running late", text: "I’m running a few minutes late. I’ll let you know when I’m close. Thanks for waiting."),
        MessageTemplate(subject: "Thank you", text: "Thanks for taking the time to talk today. I appreciated your perspective and look forward to staying in touch.")
    ]
}

struct MessageDesk: View {
    @Environment(\.modelContext) private var db
    @State private var track = false
    @State private var label = ""
    @AppStorage("friday.reply.hours") private var hours = 24
    @Environment(\.openURL) private var openURL
    @State private var cc = ""
    @State private var bcc = ""
    @State private var attachments: [LetterAttachment] = []
    @State private var person = ""
    @State private var recipient = ""
    private let standalone:Bool
    init(replySubject: String? = nil) {
        standalone = replySubject == nil
        if let replySubject {
            _channel = State(initialValue: .email)
            _subject = State(initialValue: replySubject.lowercased().hasPrefix("re:") ? replySubject : "Re: " + replySubject)
        }
    }
    @State private var picking = false
    @State private var calling = false
    private var dial: URL? {
        let number = recipient.filter { !" ()-.".contains($0) }
        guard !number.contains(where: { $0.isNewline }), number.range(of: #"^\+?[0-9]{3,15}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "tel:" + number)
    }
    @State private var channel = MessageChannel.text
    @State private var reviewing: MessageChannel?
    @State private var templates = MessageTemplate.examples
    @State private var subject = ""
    @State private var message = ""
    @State private var status = ""
    @State private var pending: MessageTemplate?
    @State private var selectedID: String?

    var body: some View {
        CompassForm {
            Section {
                Picker("Delivery", selection: $channel) {
                    ForEach(MessageChannel.allCases) { choice in Text(choice.rawValue).tag(choice) }
                }
                .pickerStyle(.segmented)
                TextField(channel == .email ? "Email (optional)" : "Phone (optional)", text: $recipient)
                    .keyboardType(channel == .email ? .emailAddress : .phonePad)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Choose from Contacts") { picking = true }
                if channel == .text, dial != nil {
                    Button("Review phone call") { calling = true }
                }
                Menu("Use a template") {
                    ForEach(templates) { template in
                        Button(template.subject) {
                            if subject.isEmpty && message.isEmpty && recipient.isEmpty && cc.isEmpty && bcc.isEmpty && attachments.isEmpty { load(template) }
                            else { pending = template }
                        }
                    }
                }
                if channel == .email {
                    DisclosureGroup("Copy recipients") {
                        TextField("Cc, comma separated", text: $cc).guideField("Cc, comma separated",empty:cc.isEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        TextField("Bcc, comma separated", text: $bcc).guideField("Bcc, comma separated",empty:bcc.isEmpty).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    }
                    TextField("Subject", text: $subject).guideField("Subject",empty:subject.isEmpty)
                }
                TextField("Write a message", text: $message, axis: .vertical)
                    .lineLimit(4...12)
                if message.contains("{name}") || message.contains("{date}") {
                    TextField("Name for {name}", text: $person).guideField("Name for {name}",empty:person.isEmpty)
                    Button("Fill name and today’s date") {
                        message = message.replacingOccurrences(of: "{date}", with: Date.now.formatted(date: .long, time: .omitted))
                            .replacingOccurrences(of: "{name}", with: person)
                    }.disabled(message.contains("{name}") && person.isEmpty)
                }
                if let selectedID, let index = templates.firstIndex(where: { $0.id == selectedID }) {
                    Button("Update template for this session") {
                        templates[index] = MessageTemplate(subject: selectedID, text: message)
                        status = "Updated the template text for this session."
                    }
                    .disabled(empty)
                }
            } footer: {
                Text("Use {name} and {date} for reusable text. Review all recipients in the system composer. Only you can tap Send.")
            }
            Section("Reply tracking") {
                NavigationLink("Check unanswered messages") { FridayReplyDesk() }
                Toggle("Track after sending",isOn:$track)
                if track {
                    TextField("Tracking label",text:$label).guideField("Tracking label",empty:label.isEmpty)
                    Stepper("Follow up after \(hours) hours",value:$hours,in:1...168)
                    Text("After a successful composer submission, saves this label in Planner. For Mail, the entered email and subject are saved in Daily log for optional Gmail matching. Changes inside Apple’s composer are not visible to Compass.").font(.caption)
                }
            }
            if channel == .email { AttachmentPanel(attachments: $attachments) }
            Section {
                CorrespondenceShelf(subject: subject, message: message) { title, body in
                    let saved = MessageTemplate(subject: title, text: body)
                    if subject.isEmpty && message.isEmpty && recipient.isEmpty && cc.isEmpty && bcc.isEmpty && attachments.isEmpty { load(saved) }
                    else { pending = saved }
                }
            }
            Section {
                Button {
                    status = ""
                    if channel.available { reviewing = channel }
                    else {
                        status = channel == .text
                            ? "Messaging is unavailable on this device. Check your Messages settings."
                            : "Set up an account in Apple Mail to send email."
                    }
                } label: {
                    Label("Review in \(channel.rawValue)", systemImage: channel == .text ? "message" : "envelope")
                }
                .disabled(empty && attachments.isEmpty)
                if !status.isEmpty { Text(status).font(.callout).textSelection(.enabled) }
            }
        }
        .modifier(RememberEntry(key:"outgoing-message",active:standalone,value:Binding(get:{
            SavedEntry(name:subject,details:message,category:channel.rawValue)
        },set:{ saved in
            subject = saved.name; message = saved.details
            if let savedChannel = MessageChannel(rawValue:saved.category ?? "") { channel = savedChannel }
            status = "Draft restored. Choose recipients and attachments again."
        })))
        .pageIdentity("MessageDesk").navigationTitle("Compose")
        .onChange(of: channel) { _, _ in status = ""; clearDelivery() }
        .sheet(isPresented: $picking) {
            ContactAddressPicker(email: channel == .email) { address in
                picking = false
                if let address { recipient = address }
            }
        }
        .alert("Call " + recipient + "?", isPresented: $calling) {
            Button("Open Phone") {
                if let dial { openURL(dial) { ok in if !ok { status = "Phone could not open this number." } } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Replace draft and clear recipients and attachments?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { template in
            Button("Replace draft", role: .destructive) { load(template) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $reviewing) { choice in
            SystemMessageComposer(channel: choice, recipient: recipient, cc: cc, bcc: bcc, attachments: attachments, subject: subject, text: message) { result, sent in
                reviewing = nil
                status = result
                defer {
                    if sent && standalone {
                        message = ""; subject = ""; clearDelivery()
                    }
                }
                if sent && track {
                    track = false
                    let context = ModelContext(db.container)
                    context.autosaveEnabled = false
                    let item = CompassTask(title:"Awaiting reply • " + (label.isEmpty ? choice.rawValue : label), dueDate:Date().addingTimeInterval(Double(hours * 3600)))
                    context.insert(item)
                    if choice == .email && !recipient.isEmpty && !subject.isEmpty {
                        let row = DailyRecord("Reply tracker",recipient + "\n" + subject,0)
                        row.sourceID = "reply:" + item.id.uuidString
                        context.insert(row)
                    }
                    do { try context.save(); status += " Added to reply tracking." }
                    catch { status += " Tracking failed. " + error.localizedDescription }
                }
            }
            .interactiveDismissDisabled()
        }
    }

    private var empty: Bool { message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func clearDelivery() {
        recipient = ""; cc = ""; bcc = ""; person = ""; attachments = []
    }

    private func load(_ template: MessageTemplate) {
        clearDelivery()
        subject = template.subject
        selectedID = template.id
        message = template.text
        status = ""
    }
}

private struct SystemMessageComposer: UIViewControllerRepresentable {
    let channel: MessageChannel
    let recipient: String
    let cc, bcc: String
    let attachments: [LetterAttachment]
    let subject: String
    let text: String
    let finish: (String,Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> UIViewController {
        switch channel {
        case .text:
            let controller = MFMessageComposeViewController()
            controller.messageComposeDelegate = context.coordinator
            controller.body = text
            if !recipient.isEmpty { controller.recipients = [recipient] }
            return controller
        case .email:
            let controller = MFMailComposeViewController()
            controller.mailComposeDelegate = context.coordinator
            if !recipient.isEmpty { controller.setToRecipients([recipient]) }
            func addresses(_ line: String) -> [String] {
                line.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
            controller.setCcRecipients(addresses(cc))
            controller.setBccRecipients(addresses(bcc))
            for file in attachments { controller.addAttachmentData(file.bytes, mimeType: file.mime, fileName: file.name) }
            controller.setSubject(subject)
            controller.setMessageBody(text, isHTML: false)
            return controller
        }
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate, MFMessageComposeViewControllerDelegate {
        private let finish: (String,Bool) -> Void
        init(finish: @escaping (String,Bool) -> Void) { self.finish = finish }

        private func report(_ value:String, sent:Bool = false) { finish(value,sent) }

        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            switch result {
            case .sent: report("Submitted to Messages. Delivery is unconfirmed.",sent:true)
            case .failed: report("Messages could not send your message.")
            case .cancelled: report("Cancelled. Your original draft is still here.")
            @unknown default: report("Check Messages for the send status.")
            }
        }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            if let error { report(error.localizedDescription); return }
            switch result {
            case .sent: report("Queued in Mail. Delivery is unconfirmed.",sent:true)
            case .saved: report("Draft saved in Mail.")
            case .failed: report("Mail could not send your email.")
            case .cancelled: report("Cancelled. Your original draft is still here.")
            @unknown default: report("Check Mail for the send status.")
            }
        }
    }
}

/// Requests a single user-picked property. Never enumerates the address book.
struct ContactAddressPicker: UIViewControllerRepresentable {
    let email: Bool
    let finish: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(email, finish) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let controller = CNContactPickerViewController()
        let key = email ? CNContactEmailAddressesKey : CNContactPhoneNumbersKey
        controller.displayedPropertyKeys = [key]
        controller.predicateForSelectionOfContact = NSPredicate(value: false)
        controller.predicateForSelectionOfProperty = NSPredicate(format: "key == %@", key)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let email: Bool
        let finish: (String?) -> Void
        init(_ email: Bool, _ finish: @escaping (String?) -> Void) { self.email = email; self.finish = finish }
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { finish(nil) }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            if email { finish(contactProperty.value as? String) }
            else { finish((contactProperty.value as? CNPhoneNumber)?.stringValue) }
        }
    }
}
