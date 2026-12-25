import Foundation
import CryptoKit
import Security

// Provider-neutral integration contracts. Credentials and live provider secrets are never embedded here.
struct CompassOAuthChallenge: Equatable {
    let state: String
    let verifier: String
    let challenge: String

    static func make() throws -> CompassOAuthChallenge {
        func randomToken() throws -> String {
            var bytes = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
                throw CompassIntegrationError.secureRandomUnavailable
            }
            return Data(bytes).base64URLEncodedString()
        }
        let verifier = try randomToken()
        let state = try randomToken()
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return CompassOAuthChallenge(state: state, verifier: verifier,
                                     challenge: Data(digest).base64URLEncodedString())
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum CompassIntegrationError: Error, Equatable {
    case secureRandomUnavailable
    case invalidConfiguration
    case expiredAuthorization
    case invalidCursor
    case providerUnavailable
    case invalidResponse
    case userApprovalRequired
    case dependencyNotComplete
    case retryLimitReached
}

struct CompassBankAccount: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let currencyCode: String
    let lastFour: String?
}

struct CompassBankTransaction: Codable, Equatable, Identifiable {
    let id: String
    let accountID: String
    let postedAt: Date
    let title: String
    let amount: Decimal
    let currencyCode: String
    let pending: Bool
}

struct CompassBankPage: Codable, Equatable {
    let transactions: [CompassBankTransaction]
    let nextCursor: String?
    let hasMore: Bool
}

protocol CompassBankProvider {
    var providerID: String { get }
    func exchangeAuthorizationCode(_ code: String, verifier: String, redirectURI: URL) async throws
    func fetchAccounts() async throws -> [CompassBankAccount]
    func fetchTransactions(accountID: String, cursor: String?) async throws -> CompassBankPage
    func revokeAuthorization() async throws
}

struct CompassBankSyncCheckpoint: Codable, Equatable {
    let accountID: String
    var cursor: String?
    var lastSuccessfulSync: Date? = nil
    var lastError: String? = nil
}

struct CompassBankSyncResult: Equatable {
    let inserted: [CompassBankTransaction]
    let duplicateCount: Int
    let nextCheckpoint: CompassBankSyncCheckpoint
    let hasMore: Bool
}

enum CompassBankSyncEngine {
    static func reconcile(page: CompassBankPage, checkpoint: CompassBankSyncCheckpoint,
                          existingIDs: Set<String>) throws -> CompassBankSyncResult {
        guard page.transactions.count <= 1000,
              page.transactions.allSatisfy({ $0.accountID == checkpoint.accountID && !$0.id.isEmpty }) else {
            throw CompassIntegrationError.invalidResponse
        }
        if page.hasMore && (page.nextCursor == nil || page.nextCursor == checkpoint.cursor) {
            throw CompassIntegrationError.invalidCursor
        }
        var seen = existingIDs
        var inserted: [CompassBankTransaction] = []
        var duplicates = 0
        for transaction in page.transactions where !transaction.pending {
            if seen.insert(transaction.id).inserted { inserted.append(transaction) }
            else { duplicates += 1 }
        }
        var next = checkpoint
        next.cursor = page.nextCursor
        next.lastSuccessfulSync = .now
        next.lastError = nil
        return CompassBankSyncResult(inserted: inserted, duplicateCount: duplicates,
                                     nextCheckpoint: next, hasMore: page.hasMore)
    }
}

struct CompassBudgetForecast: Equatable {
    let monthToDateSpend: Decimal
    let projectedMonthEndSpend: Decimal?
    let budget: Decimal
    let remainingBudget: Decimal
    let variance: Decimal?
    let generatedAt: Date

    static func make(spend: Decimal, elapsedDays: Int, totalDays: Int, budget: Decimal,
                     now: Date = .now) -> CompassBudgetForecast? {
        guard spend >= 0, budget >= 0,
              let projection = CompassFinancialReconciliation.projectedMonthEnd(
                spent: spend, elapsedDays: elapsedDays, totalDays: totalDays
              ) else { return nil }
        return CompassBudgetForecast(monthToDateSpend: spend, projectedMonthEndSpend: projection,
                                     budget: budget, remainingBudget: budget - spend,
                                     variance: budget - projection, generatedAt: now)
    }
}

enum CompassApprovedAIToolRisk: String, Codable {
    case readOnly
    case externalWrite
    case financial
}

struct CompassApprovedAITool: Codable, Equatable, Identifiable {
    let id: String
    let displayName: String
    let risk: CompassApprovedAIToolRisk
    let enabled: Bool
}

struct CompassAIToolApproval: Codable, Equatable {
    let toolID: String
    let approvedAt: Date
    let expiresAt: Date
    let approvedPayloadDigest: String
    let oneTime: Bool

    func isValid(tool: CompassApprovedAITool, payload: Data, now: Date = .now) -> Bool {
        guard tool.enabled, tool.id == toolID, expiresAt > now else { return false }
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        return digest == approvedPayloadDigest
    }
}

enum CompassAgentStepState: String, Codable {
    case pending, running, succeeded, failed, waitingForApproval, blocked
}

struct CompassAgentStep: Codable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let dependencyIDs: [UUID]
    var state: CompassAgentStepState
    var attempts: Int
    var lastError: String?

    init(id: UUID = UUID(), title: String, dependencyIDs: [UUID] = [],
         state: CompassAgentStepState = .pending, attempts: Int = 0, lastError: String? = nil) {
        self.id = id
        self.title = title
        self.dependencyIDs = dependencyIDs
        self.state = state
        self.attempts = max(0, attempts)
        self.lastError = lastError.map { String($0.prefix(300)) }
    }
}

enum CompassAgentExecutionEngine {
    static func validate(_ steps: [CompassAgentStep]) throws {
        let ids = Set(steps.map(\.id))
        guard ids.count == steps.count,
              steps.allSatisfy({ step in step.dependencyIDs.allSatisfy { dependency in ids.contains(dependency) && dependency != step.id } }) else {
            throw CompassIntegrationError.invalidConfiguration
        }
        var visiting = Set<UUID>(), visited = Set<UUID>()
        let byID = Dictionary(uniqueKeysWithValues: steps.map { ($0.id, $0) })
        func visit(_ id: UUID) throws {
            if visited.contains(id) { return }
            guard visiting.insert(id).inserted else { throw CompassIntegrationError.invalidConfiguration }
            for dependency in byID[id]?.dependencyIDs ?? [] { try visit(dependency) }
            visiting.remove(id)
            visited.insert(id)
        }
        for step in steps { try visit(step.id) }
    }

    static func readySteps(_ steps: [CompassAgentStep]) -> [UUID] {
        let states = Dictionary(uniqueKeysWithValues: steps.map { ($0.id, $0.state) })
        return steps.filter { step in
            step.state == .pending && step.dependencyIDs.allSatisfy { states[$0] == .succeeded }
        }.map(\.id)
    }

    static func retry(_ step: CompassAgentStep, error: String, maximumAttempts: Int = 5) throws -> CompassAgentStep {
        guard step.attempts < maximumAttempts else { throw CompassIntegrationError.retryLimitReached }
        var updated = step
        updated.attempts += 1
        updated.state = .pending
        updated.lastError = String(error.prefix(300))
        return updated
    }
}

enum CompassMemoryRetentionPolicy {
    static func shouldExpire(createdAt: Date, expiresAt: Date?, now: Date = .now) -> Bool {
        if let expiresAt { return expiresAt <= now }
        return false
    }

    static func boundedRecords<T>(_ records: [T], maximum: Int = 200) -> [T] {
        guard maximum > 0 else { return [] }
        return Array(records.suffix(min(maximum, 1000)))
    }
}

struct CompassScholarlyWork: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let authors: [String]
    let publishedYear: Int?
    let doi: String?
    let landingPage: URL?
    let abstract: String?
}

enum CompassScholarlySearchService {
    static func search(query: String, maximumResults: Int = 20,
                       session: URLSession = .shared) async throws -> [CompassScholarlyWork] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 300,
              let limit = min(maximumResults, 50) as Int?,
              var components = URLComponents(string: "https://api.crossref.org/works") else {
            throw CompassIntegrationError.invalidConfiguration
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: clean),
            URLQueryItem(name: "rows", value: String(max(1, min(maximumResults, 50)))
            )
        ]
        guard let url = components.url else { throw CompassIntegrationError.invalidConfiguration }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 2_000_000 else {
            throw CompassIntegrationError.providerUnavailable
        }
        let decoded = try JSONDecoder().decode(CrossrefResponse.self, from: data)
        return decoded.message.items.compactMap { item in
            guard let title = item.title?.first, !title.isEmpty else { return nil }
            let doi = item.DOI?.lowercased()
            let link = doi.flatMap { URL(string: "https://doi.org/\($0)") }
            let year = item.published?.dateParts?.first?.first
            return CompassScholarlyWork(id: doi ?? UUID().uuidString, title: title,
                                        authors: (item.author ?? []).compactMap { author in\n                                            if let name = author.name, !name.isEmpty { return name }\n                                            let name = [author.given, author.family].compactMap { $0 }.joined(separator: " ")\n                                            return name.isEmpty ? nil : name\n                                        },
                                        publishedYear: year, doi: doi, landingPage: link,
                                        abstract: item.abstract.map { String($0.prefix(12000)) })
        }
    }

    private struct CrossrefResponse: Decodable {
        let message: Message
        struct Message: Decodable { let items: [Item] }
        struct Item: Decodable {
            let title: [String]?
            let DOI: String?
            let author: [Author]?
            let published: Published?
            let abstract: String?
        }
        struct Author: Decodable { let given: String?; let family: String?; let name: String? }
        struct Published: Decodable {
            let dateParts: [[Int]]?
            enum CodingKeys: String, CodingKey { case dateParts = "date-parts" }
        }
    }
}

struct CompassResearchCitation: Codable, Equatable, Identifiable {
    let id: String
    let sourceURL: URL
    let title: String
    let excerpt: String
    let retrievedAt: Date
}

enum CompassResearchEvidenceVerifier {
    static func verify(_ citation: CompassResearchCitation, against extractedSourceText: String) -> Bool {
        guard citation.sourceURL.scheme?.lowercased() == "https",
              citation.title.count <= 500, citation.excerpt.count >= 12,
              citation.excerpt.count <= 1000, extractedSourceText.count <= 1_500_000 else { return false }
        return extractedSourceText.localizedCaseInsensitiveContains(citation.excerpt)
    }
}
