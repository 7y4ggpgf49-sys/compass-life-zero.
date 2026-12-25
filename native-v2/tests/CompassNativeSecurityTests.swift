import XCTest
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
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: String])
        var sealed = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(envelope["sealedData"])))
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
        let history = (0..<15).map { "revision-\\($0)" }
        let note = CompassPrivateNote(
            id: UUID(), created: .now, text: "Current",
            revisionHistory: history
        )
        XCTAssertEqual(note.revisionHistory.count, 10)
        XCTAssertEqual(note.revisionHistory.first, "revision-5")
        XCTAssertEqual(note.revisionHistory.last, "revision-14")
    }

}
