import Contacts
import SwiftUI

private struct CompassContactRow: Identifiable {
    let id: String
    let name: String
    let organization: String
    let emails: [String]
    let phones: [String]
}

@MainActor
struct CompassContactsView: View {
    @State private var contacts: [CompassContactRow] = []
    @State private var query = ""
    @State private var status = "Contacts are not read until you request access."
    @State private var authorized = false
    @State private var loading = false
    private let store = CNContactStore()

    private var filteredContacts: [CompassContactRow] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return contacts }
        return contacts.filter {
            $0.name.localizedCaseInsensitiveContains(clean) ||
            $0.organization.localizedCaseInsensitiveContains(clean) ||
            $0.emails.contains { $0.localizedCaseInsensitiveContains(clean) } ||
            $0.phones.contains { $0.localizedCaseInsensitiveContains(clean) }
        }
    }

    var body: some View {
        List {
            Section("Permission") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Button(loading ? "Loading contacts…" : "Request access and load contacts") {
                    requestAccess()
                }
                .disabled(loading)
                if authorized {
                    Button("Refresh contacts") { loadContacts() }
                        .disabled(loading)
                }
            }
            if authorized {
                Section("Contacts") {
                    TextField("Search name, company, email or phone", text: $query)
                        .accessibilityLabel("Search contacts")
                    if filteredContacts.isEmpty {
                        ContentUnavailableView("No matching contacts", systemImage: "person.crop.circle",
                            description: Text("Try another search or refresh your contacts."))
                    }
                    ForEach(filteredContacts) { contact in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(contact.name).font(.headline)
                            if !contact.organization.isEmpty {
                                Text(contact.organization).font(.subheadline).foregroundStyle(.secondary)
                            }
                            ForEach(contact.emails, id: \.self) { email in
                                Label(email, systemImage: "envelope").font(.caption)
                                    .textSelection(.enabled)
                            }
                            ForEach(contact.phones, id: \.self) { phone in
                                Label(phone, systemImage: "phone").font(.caption)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Section("Privacy") {
                Text("Compass reads contacts only after you request permission. This screen does not edit, delete, upload or synchronize your address book. Revoke access in iOS Settings at any time.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Contacts")
        .onChange(of: query) { _, value in
            if value.count > 160 { query = String(value.prefix(160)) }
        }
    }

    private func requestAccess() {
        guard !loading else { return }
        loading = true
        store.requestAccess(for: .contacts) { granted, error in
            Task { @MainActor in
                self.loading = false
                self.authorized = granted
                if granted {
                    self.loadContacts()
                } else {
                    self.status = error == nil
                        ? "Contacts permission was not granted. Enable access in iOS Settings if you want to use this screen."
                        : "iOS could not grant contacts access. Check Settings and try again."
                }
            }
        }
    }

    private func loadContacts() {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            request.sortOrder = .userDefault
            var loaded: [CompassContactRow] = []
            try store.enumerateContacts(with: request) { contact, stop in
                guard loaded.count < 2_000 else { stop.pointee = true; return }
                let name = CNContactFormatter.string(from: contact, style: .fullName)
                    ?? contact.organizationName
                loaded.append(CompassContactRow(
                    id: contact.identifier,
                    name: name.isEmpty ? "Unnamed contact" : String(name.prefix(180)),
                    organization: String(contact.organizationName.prefix(180)),
                    emails: contact.emailAddresses.prefix(8).map { String(String($0.value).prefix(254)) },
                    phones: contact.phoneNumbers.prefix(8).map { String($0.value.stringValue.prefix(64)) }
                ))
            }
            contacts = loaded
            authorized = true
            status = "Loaded \(loaded.count) contacts locally. No contact data was sent to a server."
        } catch {
            status = "Contacts could not be read. Check permission and try again."
        }
        loading = false
    }
}
