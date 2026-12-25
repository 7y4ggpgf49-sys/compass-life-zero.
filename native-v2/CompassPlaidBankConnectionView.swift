import Foundation
import SwiftUI
import SwiftData
import LinkKit

/// Server contract for Plaid. Plaid secrets and permanent access tokens stay on the server.
protocol CompassPlaidBackend: Sendable {
    func createLinkToken() async throws -> String
    func exchangePublicToken(_ publicToken: String, institutionName: String?) async throws
    func syncTransactions() async throws -> CompassPlaidRecords
    func fetchRecords() async throws -> CompassPlaidRecords
    func fetchBalances() async throws -> CompassPlaidBalances
    func removeConnection(itemID: String) async throws
}

struct CompassPlaidRecords: Decodable, Sendable {
    struct Item: Decodable, Sendable, Identifiable {
        let id: String
        let count: Int
    }
    struct Transaction: Decodable, Sendable, Identifiable {
        let id: String
        let date: String
        let amount: Double
        let name: String
        let currency: String?
        let pending: Bool
    }
    let last: String?
    let items: [Item]
    let transactions: [Transaction]
}

struct CompassPlaidBalances: Decodable, Sendable {
    struct Account: Decodable, Sendable, Identifiable {
        var id: String { name + (mask ?? "") }
        let name: String
        let mask: String?
        let currency: String?
        let current: Double?
        let available: Double?
        let type: String
    }
    let accounts: [Account]
    let cached: Bool
    let readAt: String
}

/// A small URLSession client for the Compass backend. The backend must authenticate the
/// current Compass user and implement these routes; do not point this at Plaid directly.
struct CompassPlaidAPIClient: CompassPlaidBackend {
    let baseURL: URL
    let bearerToken: @Sendable () async throws -> String
    var session: URLSession = .shared

    func createLinkToken() async throws -> String {
        let response: LinkTokenResponse = try await request(path: "/bank/link", method: "POST", body: EmptyBody())
        guard !response.linkToken.isEmpty else { throw CompassIntegrationError.invalidResponse }
        return response.linkToken
    }

    func exchangePublicToken(_ publicToken: String, institutionName: String?) async throws {
        guard !publicToken.isEmpty else { throw CompassIntegrationError.invalidResponse }
        let _: ExchangeResponse = try await request(
            path: "/bank/exchange",
            method: "POST",
            body: ExchangeBody(publicToken: publicToken, institutionName: institutionName)
        )
    }

    func syncTransactions() async throws -> CompassPlaidRecords {
        try await request(path: "/bank/sync", method: "POST", body: EmptyBody())
    }

    func fetchRecords() async throws -> CompassPlaidRecords {
        try await request(path: "/bank/records", method: "POST", body: EmptyBody())
    }

    func fetchBalances() async throws -> CompassPlaidBalances {
        try await request(path: "/bank/balances", method: "POST", body: EmptyBody())
    }

    func removeConnection(itemID: String) async throws {
        let _: RemoveResponse = try await request(path: "/bank/remove", method: "POST", body: RemoveBody(id: itemID))
    }

    private func request<Body: Encodable, Response: Decodable>(
        path: String, method: String, body: Body
    ) async throws -> Response {
        guard baseURL.scheme?.lowercased() == "https",
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else {
            throw CompassIntegrationError.invalidConfiguration
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await bearerToken())", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        guard data.count <= 256_000,
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw CompassIntegrationError.providerUnavailable
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private struct EmptyBody: Encodable {}
    private struct LinkTokenResponse: Decodable { let linkToken: String; let ticket: String? }
    private struct ExchangeBody: Encodable {
        let publicToken: String
        let institutionName: String?
    }
    private struct ExchangeResponse: Decodable {
        let connected: Bool
    }
    private struct RemoveBody: Encodable { let id: String }
    private struct RemoveResponse: Decodable { let removed: Bool }

}

/// Native Plaid Link screen. The backend owns token creation, token exchange, account
/// storage, transaction sync, webhook verification, and encrypted access-token storage.
@MainActor
struct CompassPlaidBankConnectionView: View {
    let backend: any CompassPlaidBackend
    @SwiftUI.Environment(\.modelContext) private var modelContext
    @Query private var existingMoneyEntries: [CompassEntry]

    @State private var linkSession: PlaidLinkSession?
    @State private var isPresentingLink = false
    @State private var isReady = false
    @State private var isLoading = false
    @State private var status = "Connect Chime or another supported bank."
    @State private var errorMessage: String?
    @State private var records: CompassPlaidRecords?
    @State private var balances: CompassPlaidBalances?
    @State private var pendingDisconnectID: String?

    var body: some View {
        List {
            Section {
                Label("Secure bank connection", systemImage: "lock.shield")
                    .font(.headline)
                Text("Compass uses Plaid Link. Your bank login is entered in Plaid's secure flow, not in Compass.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await prepareLink() }
                } label: {
                    HStack {
                        if isLoading { ProgressView() }
                        Text(isLoading ? "Preparing secure connection…" : "Connect bank account")
                    }
                }
                .disabled(isLoading || isPresentingLink)
                .sheet(isPresented: $isPresentingLink) {
                    linkSession?.sheet()
                }
            }
            Section("Connection status") {
                Text(status)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                Button {
                    Task { await refreshBankData(sync: true) }
                } label: {
                    Label("Refresh balances and transactions", systemImage: "arrow.clockwise")
                }
                .disabled(isLoading)
            }
            if let records, !records.items.isEmpty {
                Section("Linked institutions") {
                    ForEach(records.items) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("Connected institution")
                                Text("\(item.count) transactions stored")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Disconnect", role: .destructive) {
                                pendingDisconnectID = item.id
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            if let balances {
                Section("Linked accounts") {
                    if balances.accounts.isEmpty {
                        Text("No linked accounts were returned.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(balances.accounts) { account in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(account.name).font(.headline)
                            Text([account.type, account.mask.map { "•••• \($0)" }].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                            if let current = account.current {
                                LabeledContent("Current", value: current.formatted(.currency(code: account.currency ?? "USD")))
                            }
                            if let available = account.available {
                                LabeledContent("Available", value: available.formatted(.currency(code: account.currency ?? "USD")))
                            }
                        }
                    }
                }
            }
            if let records {
                Section("Imported transactions") {
                    Text("\(records.transactions.count) recent transactions across \(records.items.count) linked items")
                        .font(.caption).foregroundStyle(.secondary)
                    Button {
                        importTransactionsIntoLedger()
                    } label: {
                        Label("Import new transactions into Money", systemImage: "square.and.arrow.down")
                    }
                    .disabled(records.transactions.isEmpty)
                    ForEach(records.transactions.prefix(100)) { transaction in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(transaction.name)
                                Text(transaction.date + (transaction.pending ? " · Pending" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(transaction.amount.formatted(.currency(code: transaction.currency ?? "USD")))
                        }
                    }
                }
            }
            Section {
                Text("After linking, Compass will import eligible account balances and transactions through its secure backend. Transaction refresh timing depends on the bank and Plaid.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Bank Connections")
        .task { await refreshBankData(sync: false) }
        .confirmationDialog("Disconnect this bank?", isPresented: Binding(
            get: { pendingDisconnectID != nil },
            set: { if !$0 { pendingDisconnectID = nil } }
        ), titleVisibility: .visible) {
            Button("Disconnect bank", role: .destructive) {
                guard let id = pendingDisconnectID else { return }
                Task { await disconnect(itemID: id) }
                pendingDisconnectID = nil
            }
            Button("Cancel", role: .cancel) { pendingDisconnectID = nil }
        } message: {
            Text("Compass will remove the saved bank connection and stop syncing this institution.")
        }
    }

    private func prepareLink() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let token = try await backend.createLinkToken()
            let configuration = LinkTokenConfiguration(
                token: token,
                onSuccess: { success in
                    Task { @MainActor in
                        await finishLink(publicToken: success.publicToken,
                                         institutionName: success.metadata.institution.name)
                    }
                },
                onExit: { exit in
                    Task { @MainActor in
                        isPresentingLink = false
                        if let error = exit.error {
                            errorMessage = error.displayMessage ?? "Bank connection was cancelled or could not be completed."
                        }
                    }
                },
                onEvent: nil,
                onLoad: {
                    Task { @MainActor in isReady = true }
                }
            )
            linkSession = try Plaid.createPlaidLinkSession(configuration: configuration)
            isReady = true
            isPresentingLink = true
            status = "Choose Chime in Plaid Link to authorize the accounts you want to share."
        } catch {
            errorMessage = "Unable to start bank linking. Check your connection and try again."
            status = "Bank connection not started."
        }
    }

    private func finishLink(publicToken: String, institutionName: String?) async {
        isPresentingLink = false
        isLoading = true
        defer { isLoading = false }
        do {
            try await backend.exchangePublicToken(publicToken, institutionName: institutionName)
            status = "Bank linked. Loading account balances and transactions."
            errorMessage = nil
            await refreshBankData(sync: true)
        } catch {
            status = "Bank authorization completed, but Compass could not finish saving the connection."
            errorMessage = "Try again. The secure backend must complete the token exchange."
        }
    }

    private func disconnect(itemID: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await backend.removeConnection(itemID: itemID)
            status = "Bank connection removed."
            await refreshBankData(sync: false)
        } catch {
            status = "Bank connection could not be removed."
            errorMessage = "Try again after checking the network connection."
        }
    }

    private func importTransactionsIntoLedger() {
        guard let records else { return }
        var knownIDs = Set(existingMoneyEntries.compactMap { entry -> String? in
            guard entry.moduleID == "money", entry.details.hasPrefix("Plaid transaction ID: ") else { return nil }
            return entry.details.components(separatedBy: "\n").first?.replacingOccurrences(of: "Plaid transaction ID: ", with: "")
        })
        var importedEntries: [CompassEntry] = []
        for transaction in records.transactions where !transaction.pending && !knownIDs.contains(transaction.id) {
            let isIncome = transaction.amount < 0
            let amount = abs(transaction.amount)
            guard amount.isFinite, amount > 0, amount < 1_000_000_000,
                  let transactionDate = Self.transactionDate(transaction.date) else { continue }
            let details = "Plaid transaction ID: \(transaction.id)\nImported from Plaid. Date: \(transaction.date)"
            let entry = CompassEntry(
                moduleID: "money",
                title: transaction.name,
                details: details,
                category: isIncome ? "Income" : "Expense",
                amount: amount
            )
            entry.createdAt = transactionDate
            entry.updatedAt = transactionDate
            modelContext.insert(entry)
            importedEntries.append(entry)
            knownIDs.insert(transaction.id)
        }
        guard !importedEntries.isEmpty else {
            status = "No new posted transactions to import."
            return
        }
        do {
            try modelContext.save()
            status = "Imported \(importedEntries.count) new transactions into Money."
        } catch {
            for entry in importedEntries {
                modelContext.delete(entry)
            }
            try? modelContext.save()
            status = "Transactions were not imported because Compass could not save the Money ledger. Try again."
            errorMessage = "The local ledger save failed. No new imported entries were retained."
        }
    }

    private static func transactionDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private func refreshBankData(sync: Bool) async {
        isLoading = true
        defer { isLoading = false }
        do {
            if sync { records = try await backend.syncTransactions() }
            else { records = try await backend.fetchRecords() }
            balances = try await backend.fetchBalances()
            status = "Bank data refreshed. \(records?.transactions.count ?? 0) transactions are available."
            errorMessage = nil
        } catch {
            status = "Bank is linked, but the latest data could not be refreshed."
            errorMessage = "Check the connection and try refreshing again."
        }
    }
}
