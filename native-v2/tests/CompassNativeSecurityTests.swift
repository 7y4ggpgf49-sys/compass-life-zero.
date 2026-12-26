import XCTest
import SwiftData
@testable import CompassNativeV2

final class CompassNativeSecurityTests: XCTestCase {
    func testEncryptedBackupRoundTrip() throws {
        let clear = Data("Compass encrypted archive test".utf8)
        let passphrase = "Correct Horse Battery Staple 2026"
        let encrypted = try CompassEncryptedArchiveService.encrypt(clear, passphrase: passphrase)
        XCTAssertNotEqual(encrypted, clear)
        XCTAssertEqual(try CompassEncryptedArchiveService.decrypt(encrypted, passphrase: passphrase), clear)
    }

    func testEncryptedBackupRejectsWrongPassphrase() throws {
        let encrypted = try CompassEncryptedArchiveService.encrypt(
            Data("private archive".utf8),
            passphrase: "Long enough passphrase"
        )
        XCTAssertThrowsError(
            try CompassEncryptedArchiveService.decrypt(encrypted, passphrase: "Wrong passphrase")
        )
    }

    func testEncryptedBackupRejectsTampering() throws {
        let original = try CompassEncryptedArchiveService.encrypt(
            Data("private archive".utf8),
            passphrase: "Long enough passphrase"
        )
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
        var sealed = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(envelope["sealedData"] as? String)))
        sealed[sealed.startIndex] ^= 1
        envelope["sealedData"] = sealed.base64EncodedString()
        let tampered = try JSONSerialization.data(withJSONObject: envelope)
        XCTAssertThrowsError(
            try CompassEncryptedArchiveService.decrypt(tampered, passphrase: "Long enough passphrase")
        )
    }

    func testEncryptedBackupRequiresMinimumPassphraseLength() {
        XCTAssertThrowsError(
            try CompassEncryptedArchiveService.encrypt(Data("test".utf8), passphrase: "short")
        )
    }

    func testNetworkPolicyAllowsOrdinaryPublicHostname() {
        XCTAssertTrue(CompassNetworkPolicy.isAllowedPublicHTTPSHost("example.com"))
    }

    func testNetworkPolicyRejectsPrivateAndReservedHosts() {
        for host in ["127.0.0.1", "10.0.0.1", "192.168.1.1",
                     "169.254.1.1", "100.64.0.1", "224.0.0.1",
                     "198.18.0.1", "203.0.113.8", "localhost"] {
            XCTAssertFalse(CompassNetworkPolicy.isAllowedPublicHTTPSHost(host), "Unexpectedly allowed \(host)")
        }
    }

    func testNetworkPolicyRequiresHTTPS() {
        var components = URLComponents(string: "https://example.com")!
        XCTAssertTrue(CompassNetworkPolicy.isAllowedHTTPSURL(components))
        components.scheme = "http"
        XCTAssertFalse(CompassNetworkPolicy.isAllowedHTTPSURL(components))
    }
    func testPrivateNoteDecodesLegacyEncryptedVaultRecordShape() throws {
        let id = UUID()
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let payload: [String: Any] = [
            "id": id.uuidString,
            "created": created.timeIntervalSinceReferenceDate,
            "text": "Legacy private note"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let note = try JSONDecoder().decode(CompassPrivateNote.self, from: data)
        XCTAssertEqual(note.id, id)
        XCTAssertEqual(note.text, "Legacy private note")
        XCTAssertEqual(note.category, "General")
        XCTAssertEqual(note.updated, note.created)
        XCTAssertNil(note.expiresAt)
        XCTAssertTrue(note.revisionHistory.isEmpty)
    }

    func testPrivateNoteRevisionHistoryIsBoundedToTenEntries() {
        let history = (0..<15).map { "revision-\($0)" }
        let note = CompassPrivateNote(
            id: UUID(), created: .now, text: "Current",
            revisionHistory: history
        )
        XCTAssertEqual(note.revisionHistory.count, 10)
        XCTAssertEqual(note.revisionHistory.first, "revision-5")
        XCTAssertEqual(note.revisionHistory.last, "revision-14")
    }

    func testPlanningEngineRejectsDependencyCycles() {
        let a = UUID(), b = UUID()
        XCTAssertThrowsError(try CompassPlanningEngine.validate(nodes: [
            CompassPlanningNode(id: a, prerequisiteID: b, isComplete: false),
            CompassPlanningNode(id: b, prerequisiteID: a, isComplete: false)
        ])) { error in
            XCTAssertEqual(error as? CompassPlanningEngine.ValidationError, .dependencyCycle)
        }
    }

    func testPlanningEngineRecoversBoundedRecurringOccurrences() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z")!
        let cutoff = ISO8601DateFormatter().date(from: "2026-01-05T00:00:00Z")!
        let dates = CompassPlanningEngine.recoverOccurrences(due: start, frequency: "Daily",
                                                               through: cutoff, calendar: calendar)
        XCTAssertEqual(dates.count, 4)
    }

    func testMilestoneStateAndDependencyBlock() {
        let prerequisite = UUID(), task = UUID()
        let nodes = [
            CompassPlanningNode(id: prerequisite, prerequisiteID: nil, isComplete: false),
            CompassPlanningNode(id: task, prerequisiteID: prerequisite, isComplete: false)
        ]
        XCTAssertTrue(CompassPlanningEngine.isBlocked(nodes[1], nodes: nodes))
        XCTAssertEqual(CompassPlanningEngine.milestoneState(target: .distantPast, completed: false), "Overdue")
        XCTAssertEqual(CompassPlanningEngine.milestoneState(target: .distantPast, completed: true), "Complete")
    }

    func testMilestoneVerificationRequiresLinkedTaskCompletion() {
        XCTAssertFalse(CompassPlanningEngine.canVerifyMilestone(isComplete: false, requiredTaskComplete: false))
        XCTAssertTrue(CompassPlanningEngine.canVerifyMilestone(isComplete: false, requiredTaskComplete: true))
        XCTAssertTrue(CompassPlanningEngine.canVerifyMilestone(isComplete: false, requiredTaskComplete: nil))
        XCTAssertTrue(CompassPlanningEngine.canVerifyMilestone(isComplete: true, requiredTaskComplete: false))
    }

    func testFinancialReconciliationAndForecast() {
        let date = ISO8601DateFormatter().date(from: "2026-12-01T12:00:00Z")!
        let first = CompassFinancialTransaction(date: date, title: "Coffee Shop", amount: 4.50,
                                                account: "Checking", externalID: "txn-1")
        let duplicate = CompassFinancialTransaction(date: date, title: " coffee   shop ", amount: 4.50,
                                                    account: "Checking", externalID: "txn-2")
        XCTAssertEqual(CompassFinancialReconciliation.classify([first, duplicate], existing: [first]),
                       [.matched, .duplicate])
        XCTAssertEqual(CompassFinancialReconciliation.projectedMonthEnd(spent: 100, elapsedDays: 10, totalDays: 30), 300)
        let separatePurchase = CompassFinancialTransaction(
            date: date.addingTimeInterval(3600), title: "Coffee Shop", amount: 4.50,
            account: "Checking", externalID: "txn-3"
        )
        XCTAssertEqual(CompassFinancialReconciliation.classify([separatePurchase], existing: [first]), [.unmatched])
    }

    func testHealthAnalyticsIgnoresMissingAndInvalidValues() {
        let points = [
            CompassHealthMetricPoint(date: .now, value: 100),
            CompassHealthMetricPoint(date: .now, value: nil),
            CompassHealthMetricPoint(date: .now, value: .nan),
            CompassHealthMetricPoint(date: .now, value: 200)
        ]
        let result = CompassHealthAnalytics.summarize(points, target: 150)
        XCTAssertEqual(result.average, 150)
        XCTAssertEqual(result.best, 200)
        XCTAssertEqual(result.daysMeetingTarget, 1)
        XCTAssertEqual(result.recordedDays, 2)
        XCTAssertEqual(result.completionRate, 0.5)
    }

    func testCalendarConflictDetectorFindsOnlyOverlappingEvents() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let events = [
            CompassCalendarConflict(eventID: "overlap", start: base.addingTimeInterval(300),
                                     end: base.addingTimeInterval(900)),
            CompassCalendarConflict(eventID: "before", start: base.addingTimeInterval(-900),
                                     end: base),
            CompassCalendarConflict(eventID: "self", start: base, end: base.addingTimeInterval(600))
        ]
        XCTAssertEqual(CompassCalendarConflictDetector.overlaps(
            start: base, end: base.addingTimeInterval(600), existing: events, excluding: "self"
        ).map(\.eventID), ["overlap"])
    }

    func testOfflineQueueBackoffAndSyncConflictPolicy() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let operation = CompassQueuedOperation(resourceKey: "calendar:event:1", payload: Data([1]))
        let retry = CompassOfflineQueuePolicy.scheduleRetry(operation, error: "temporary", at: now)
        XCTAssertEqual(retry.attempts, 1)
        XCTAssertEqual(retry.nextAttemptAt, now.addingTimeInterval(5))
        XCTAssertEqual(CompassOfflineQueuePolicy.due([retry], at: now).count, 0)
        XCTAssertEqual(CompassSyncConflictResolver.resolve(localUpdated: now, remoteUpdated: now.addingTimeInterval(1),
                                                            localHasUnsyncedChanges: true), .needsUserReview)
    }

    func testStudioRTFExportPreservesTextOnImport() throws {
        let original = "Compass Studio rich text round trip"
        let document = try CompassRTFDocument(text: original)
        let imported = try NSAttributedString(
            data: document.data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
        XCTAssertEqual(imported.string, original)
    }

    func testMoneyCSVImportSkipsDuplicatesAndRejectsInvalidRows() throws {
        let container = try ModelContainer(
            for: CompassEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let csv = """
        Date,Type,Description,Amount,Details
        2026-12-25T10:00:00Z,Expense,"Coffee, cafe",4.50,Category: Food
        2026-12-25T10:00:00Z,Expense,"COFFEE, CAFE",4.50,Category: Food
        invalid-date,Expense,Bad row,not-a-number,Category: Food
        """
        let outcome = try CompassMoneyCSVImporter.importFile(Data(csv.utf8), into: context)
        XCTAssertEqual(outcome.inserted, 1)
        XCTAssertEqual(outcome.skipped, 1)
        XCTAssertEqual(outcome.invalid, 1)
        let imported = try context.fetch(FetchDescriptor<CompassEntry>())
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(imported.first?.title, "Coffee, cafe")
        XCTAssertEqual(imported.first?.createdAt, ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z"))
    }

    func testDOCXRoundTripPreservesHeadingAndParagraphText() throws {
        let source = "# Main heading\\n## Subheading\\nBody text\\n- Action item"
        let archive = try CompassOfficeDocumentService.exportDOCX(source)
        let restored = try CompassOfficeDocumentService.importDOCX(archive)
        XCTAssertEqual(restored.trimmingCharacters(in: .newlines), source)
    }

    func testXLSXRoundTripPreservesRowsAndColumns() throws {
        let source = "Name\\tAmount\\nCoffee\\t4.50\\nTea\\t2.00"
        let archive = try CompassOfficeDocumentService.exportXLSX(source)
        let restored = try CompassOfficeDocumentService.importXLSX(archive)
        XCTAssertEqual(restored, source)
    }


    func testRecurringTaskRecoveryProducesBoundedSequentialDates() {
        let formatter = ISO8601DateFormatter()
        let due = formatter.date(from: "2026-12-01T09:00:00Z")!
        let cutoff = formatter.date(from: "2026-12-04T09:00:00Z")!
        let recovered = CompassPlanningEngine.recoverOccurrences(
            due: due, frequency: "Daily", through: cutoff
        )
        XCTAssertEqual(recovered, [
            formatter.date(from: "2026-12-02T09:00:00Z")!,
            formatter.date(from: "2026-12-03T09:00:00Z")!,
            formatter.date(from: "2026-12-04T09:00:00Z")!
        ])
        XCTAssertEqual(CompassPlanningEngine.recoverOccurrences(
            due: due, frequency: "Daily", through: cutoff, maximum: 2
        ).count, 2)
        XCTAssertTrue(CompassPlanningEngine.recoverOccurrences(
            due: due, frequency: "Unsupported", through: cutoff
        ).isEmpty)
    }


    func testCalendarConflictDetectionIncludesCrossMidnightEvents() {
        let start = ISO8601DateFormatter().date(from: "2026-12-25T23:30:00Z")!
        let end = ISO8601DateFormatter().date(from: "2026-12-26T00:30:00Z")!
        let existing = [CompassCalendarConflict(
            eventID: "overnight",
            start: ISO8601DateFormatter().date(from: "2026-12-25T23:00:00Z")!,
            end: ISO8601DateFormatter().date(from: "2026-12-26T01:00:00Z")!
        )]
        XCTAssertEqual(CompassCalendarConflictDetector.overlaps(
            start: start, end: end, existing: existing
        ).map(\.eventID), ["overnight"])
    }


    func testOAuthPKCEChallengeUsesURLSafeDistinctValues() throws {
        let challenge = try CompassOAuthChallenge.make()
        XCTAssertFalse(challenge.state.isEmpty)
        XCTAssertFalse(challenge.verifier.isEmpty)
        XCTAssertFalse(challenge.challenge.isEmpty)
        XCTAssertFalse(challenge.state.contains("+"))
        XCTAssertFalse(challenge.challenge.contains("/"))
        XCTAssertNotEqual(challenge.verifier, challenge.challenge)
    }

    func testBankSyncDeduplicatesStableProviderTransactionIDs() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let first = CompassBankTransaction(id: "provider-1", accountID: "checking",
                                           postedAt: date, title: "Coffee", amount: 4.5,
                                           currencyCode: "USD", pending: false)
        let second = CompassBankTransaction(id: "provider-2", accountID: "checking",
                                            postedAt: date, title: "Tea", amount: 2,
                                            currencyCode: "USD", pending: false)
        let page = CompassBankPage(transactions: [first, second], nextCursor: "cursor-2", hasMore: true)
        let result = try CompassBankSyncEngine.reconcile(
            page: page, checkpoint: CompassBankSyncCheckpoint(accountID: "checking", cursor: "cursor-1"),
            existingIDs: ["provider-1"]
        )
        XCTAssertEqual(result.inserted.map(\.id), ["provider-2"])
        XCTAssertEqual(result.duplicateCount, 1)
        XCTAssertEqual(result.nextCheckpoint.cursor, "cursor-2")
        XCTAssertTrue(result.hasMore)
    }

    func testBankSyncRejectsNonAdvancingPaginationCursor() {
        let page = CompassBankPage(transactions: [], nextCursor: "same", hasMore: true)
        XCTAssertThrowsError(try CompassBankSyncEngine.reconcile(
            page: page, checkpoint: CompassBankSyncCheckpoint(accountID: "checking", cursor: "same"),
            existingIDs: []
        ))
    }

    func testBudgetForecastRejectsInvalidInputsAndCalculatesVariance() {
        let forecast = CompassBudgetForecast.make(spend: 100, elapsedDays: 10,
                                                  totalDays: 30, budget: 250)
        XCTAssertEqual(forecast?.projectedMonthEndSpend, 300)
        XCTAssertEqual(forecast?.remainingBudget, 150)
        XCTAssertEqual(forecast?.variance, -50)
        XCTAssertNil(CompassBudgetForecast.make(spend: -1, elapsedDays: 10,
                                                totalDays: 30, budget: 250))
    }

    func testAgentEngineValidatesDependenciesAndFindsRunnableSteps() throws {
        let first = CompassAgentStep(title: "Research")
        let second = CompassAgentStep(title: "Summarize", dependencyIDs: [first.id])
        try CompassAgentExecutionEngine.validate([first, second])
        XCTAssertEqual(CompassAgentExecutionEngine.readySteps([first, second]), [first.id])
        var completed = first
        completed.state = .succeeded
        XCTAssertEqual(CompassAgentExecutionEngine.readySteps([completed, second]), [second.id])
    }

    func testAgentEngineRejectsCyclesAndRetriesWithinLimit() throws {
        let a = UUID(), b = UUID()
        XCTAssertThrowsError(try CompassAgentExecutionEngine.validate([
            CompassAgentStep(id: a, title: "A", dependencyIDs: [b]),
            CompassAgentStep(id: b, title: "B", dependencyIDs: [a])
        ]))
        let step = CompassAgentStep(title: "Retry", attempts: 1)
        let retried = try CompassAgentExecutionEngine.retry(step, error: "temporary")
        XCTAssertEqual(retried.attempts, 2)
        XCTAssertEqual(retried.state, .pending)
        XCTAssertThrowsError(try CompassAgentExecutionEngine.retry(
            CompassAgentStep(title: "Done", attempts: 5), error: "again"
        ))
    }

    func testMemoryRetentionHonorsExplicitExpiryAndBoundsRecords() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(CompassMemoryRetentionPolicy.shouldExpire(
            createdAt: now.addingTimeInterval(-100), expiresAt: now, now: now
        ))
        XCTAssertFalse(CompassMemoryRetentionPolicy.shouldExpire(
            createdAt: now.addingTimeInterval(-100), expiresAt: nil, now: now
        ))
        XCTAssertEqual(CompassMemoryRetentionPolicy.boundedRecords(Array(0..<300)).count, 200)
    }

    func testResearchCitationRequiresHTTPSAndVerifiableExcerpt() {
        let citation = CompassResearchCitation(
            id: "doi-1", sourceURL: URL(string: "https://doi.org/10.1234/example")!,
            title: "A source title", excerpt: "verifiable evidence excerpt",
            retrievedAt: .now
        )
        XCTAssertTrue(CompassResearchEvidenceVerifier.verify(
            citation, against: "This page contains a verifiable evidence excerpt for the claim."
        ))
        XCTAssertFalse(CompassResearchEvidenceVerifier.verify(
            citation, against: "This page contains unrelated text only."
        ))
    }


    func testTransactionalDeletionDeduplicatesAndPersistsRemoval() throws {
        let container = try ModelContainer(
            for: CompassEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let first = CompassEntry(moduleID: "money", title: "First")
        let second = CompassEntry(moduleID: "planning", title: "Second")
        context.insert(first)
        context.insert(second)
        try context.save()

        try CompassDeletionService.delete([first, first, second], from: context)

        let remaining = try context.fetch(FetchDescriptor<CompassEntry>())
        XCTAssertTrue(remaining.isEmpty)
    }

    func testTransactionalDeletionTreatsEmptySelectionAsNoOp() throws {
        let container = try ModelContainer(
            for: CompassEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let entry = CompassEntry(moduleID: "money", title: "Keep")
        context.insert(entry)
        try context.save()

        try CompassDeletionService.delete([], from: context)

        let remaining = try context.fetch(FetchDescriptor<CompassEntry>())
        XCTAssertEqual(remaining.map(\.id), [entry.id])
    }

    func testNetworkPolicyRejectsCredentialsNonstandardPortsAndLocalDomains() {
        var components = URLComponents(string: "https://example.com")!
        components.user = "user"
        components.password = "password"
        XCTAssertFalse(CompassNetworkPolicy.isAllowedHTTPSURL(components))

        components.user = nil
        components.password = nil
        components.port = 8443
        XCTAssertFalse(CompassNetworkPolicy.isAllowedHTTPSURL(components))

        for host in ["printer.local", "router.home", "service.internal",
                     "-invalid.example", "invalid-.example", "two..labels.example"] {
            XCTAssertFalse(CompassNetworkPolicy.isAllowedPublicHTTPSHost(host), "Unexpectedly allowed \(host)")
        }
    }
}
