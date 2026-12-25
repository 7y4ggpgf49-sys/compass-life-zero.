import Foundation
import SwiftData
import CryptoKit
import CommonCrypto

enum CompassLegacyVaultImporter {
    struct Result {
        let inserted: Int
        let skipped: Int
        let tasks: Int
        let goals: Int
        let bills: Int
        let logs: Int
        let chat: Int
        let unsupportedSections: [String]
    }

    static func importBackup(_ data: Data, passphrase: String, into context: ModelContext) throws -> Result {
        guard data.count <= 20 * 1024 * 1024,
              !passphrase.isEmpty, passphrase.count <= 1024 else {
            throw ImportError.invalidBackup
        }
        guard let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              (envelope["v"] as? Int) == 1,
              let saltText = envelope["salt"] as? String,
              let ivText = envelope["iv"] as? String,
              let cipherText = envelope["data"] as? String,
              let salt = Data(base64Encoded: saltText),
              let iv = Data(base64Encoded: ivText),
              let encrypted = Data(base64Encoded: cipherText),
              salt.count == 16, iv.count == 12,
              encrypted.count >= 16, encrypted.count <= 16 * 1024 * 1024 else {
            throw ImportError.invalidBackup
        }

        let key = try deriveKey(passphrase: passphrase, salt: salt)
        let tag = Data(encrypted.suffix(16))
        let ciphertext = Data(encrypted.dropLast(16))
        let nonce = try AES.GCM.Nonce(data: iv)
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
        let plaintext = try AES.GCM.open(box, using: SymmetricKey(data: key))
        guard let state = try JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
              (state["v"] as? Int) == 1 else {
            throw ImportError.invalidState
        }

        let existing = try context.fetch(FetchDescriptor<CompassEntry>())
        var importedIDs = Set(existing.map(\.id))
        var inserted = 0
        var skipped = 0
        var counts = [String: Int]()

        func add(_ sourceID: String, _ module: String, _ title: String, _ details: String,
                 _ category: String, _ amount: Double? = nil, _ complete: Bool = false,
                 _ createdAt: Date? = nil, _ updatedAt: Date? = nil) -> Bool {
            guard CompassModuleCatalog.all.contains(where: { $0.id == module }),
                  !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title.count <= 500, details.count <= 12000,
                  amount == nil || (amount?.isFinite == true && abs(amount ?? 0) < 1_000_000_000) else {
                skipped += 1
                return false
            }
            let id = stableID(sourceID)
            guard !importedIDs.contains(id) else { skipped += 1; return false }
            importedIDs.insert(id)
            let entry = CompassEntry(moduleID: module, title: title, details: details,
                                     category: category, amount: amount)
            entry.id = id
            entry.isComplete = complete
            let created = createdAt ?? .now
            entry.createdAt = created
            entry.updatedAt = max(created, updatedAt ?? created)
            context.insert(entry)
            inserted += 1
            counts[module, default: 0] += 1
            return true
        }

        try context.transaction {
        let tasks = boundedObjects(state["tasks"])
        for (index, item) in tasks.enumerated() {
            guard let title = item["title"] as? String else { skipped += 1; continue }
            let due = item["date"] as? String ?? ""
            _ = add("task|\(item["id"] as? String ?? String(index))", "planning", title,
                due.isEmpty ? "" : "Due: \(due)", "Task", nil, item["done"] as? Bool ?? false,
                legacyDate(item["created"] ?? item["createdAt"]), legacyDate(item["updated"] ?? item["updatedAt"]))
        }

        let goals = boundedObjects(state["goals"])
        for (index, item) in goals.enumerated() {
            guard let title = item["title"] as? String else { skipped += 1; continue }
            let target = finiteNumber(item["target"])
            let progress = finiteNumber(item["progress"])
            let due = item["date"] as? String ?? ""
            let progressText = progress.map(String.init) ?? "0"
            let detailParts: [String?] = ["Progress: \(progressText)",
                                           due.isEmpty ? nil : "Deadline: \(due)"]
                                           due.isEmpty ? nil : "Deadline: \(due)"]
            let detail = detailParts.compactMap { $0 }.joined(separator: "\n")
            _ = add("goal|\(item["id"] as? String ?? String(index))", "planning", title, detail, "Goal", target, false,
                legacyDate(item["created"] ?? item["createdAt"]), legacyDate(item["updated"] ?? item["updatedAt"]))
        }

        let bills = boundedObjects(state["bills"])
        for (index, item) in bills.enumerated() {
            guard let title = item["title"] as? String else { skipped += 1; continue }
            let amount = finiteNumber(item["amount"])
            let date = item["date"] as? String ?? ""
            let repeatText = item["repeat"] as? String ?? "once"
            let category = item["category"] as? String ?? "Bill"
            let detail = ["Due: \(date)", "Frequency: \(repeatText)", "Category: \(category)"].joined(separator: "\n")
            add("bill|\(item["id"] as? String ?? String(index))", "money", title, detail,
                "Bill", amount, item["paid"] as? Bool ?? false,
                legacyDate(item["created"] ?? item["createdAt"]), legacyDate(item["updated"] ?? item["updatedAt"]))
            counts["bill", default: 0] += 1
        }

        let logs = boundedObjects(state["logs"])
        for (index, item) in logs.enumerated() {
            guard let type = item["type"] as? String else { skipped += 1; continue }
            let title = item["note"] as? String ?? type.capitalized
            let amount = finiteNumber(item["amount"])
            let date = item["date"] as? String ?? ""
            let module = (type == "expense" || type == "income") ? "money" : "health"
            let sourceCategory = item["category"] as? String ?? "Other"
            let category = type == "income" ? "Income" : (type == "expense" ? "Expense" : "Legacy log • \(type)")
            let extra = item.filter { !["id","type","amount","note","date","created","category"].contains($0.key) }
            let extraText = (try? JSONSerialization.data(withJSONObject: extra, options: [.sortedKeys]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let details = [date.isEmpty ? nil : "Date: \(date)",
                           (module == "money" ? "Category: \(sourceCategory)" : nil),
                           extraText.isEmpty ? nil : extraText]
                .compactMap { $0 }.joined(separator: "\n")
            _ = add("log|\(item["id"] as? String ?? String(index))", module, title, details,
                category, amount, false,
                legacyDate(item["created"] ?? item["createdAt"]), legacyDate(item["updated"] ?? item["updatedAt"]))
        }

        let chat = boundedObjects(state["chat"])
        for (index, item) in chat.enumerated() {
            guard let text = item["text"] as? String else { skipped += 1; continue }
            let role = item["role"] as? String ?? "Message"
            _ = add("chat|\(index)|\(role)|\(text)", "chat", role.capitalized, text, "Imported conversation", nil, false,
                legacyDate(item["created"] ?? item["createdAt"]), legacyDate(item["updated"] ?? item["updatedAt"]))
        }

        if let settings = state["settings"] as? [String: Any],
           let clean = sanitizeSettings(settings),
           let data = try? JSONSerialization.data(withJSONObject: clean, options: [.sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            _ = add("settings|legacy-v1", "system", "Imported Compass settings", text, "Legacy settings")
        }

        }
        let supportedSections: Set<String> = ["v", "tasks", "goals", "bills", "logs", "chat", "settings"]
        let unsupportedSections = state.keys.filter { !supportedSections.contains($0) }.sorted().prefix(50).map { $0 }
        return Result(inserted: inserted, skipped: skipped,
                      tasks: counts["task", default: 0], goals: counts["goal", default: 0],
                      bills: counts["bill", default: 0], logs: counts["log", default: 0],
                      chat: counts["chat", default: 0], unsupportedSections: unsupportedSections)
    }

    private static func sanitizeSettings(_ settings: [String: Any]) -> [String: Any]? {
        let sensitiveFragments = ["apikey", "token", "secret", "password", "credential",
                                  "authorization", "cookie", "session", "privatekey", "refresh"]
        var clean: [String: Any] = [:]
        for (key, value) in settings {
            let normalized = key.lowercased().filter { $0.isLetter || $0.isNumber }
            guard !sensitiveFragments.contains(where: { normalized.contains($0) }) else { continue }
            if let dictionary = value as? [String: Any] {
                if let safe = sanitizeSettings(dictionary) { clean[key] = safe }
            } else if let array = value as? [Any] {
                clean[key] = array.compactMap { item -> Any? in
                    if let nested = item as? [String: Any] { return sanitizeSettings(nested) }
                    if item is NSNull { return nil }
                    return item
                }
            } else if !(value is NSNull) {
                clean[key] = value
            }
        }
        return clean.isEmpty ? nil : clean
    }

    private static func boundedObjects(_ value: Any?) -> [[String: Any]] {
        guard let values = value as? [[String: Any]], values.count <= 50000 else { return [] }
        return values
    }

    private static func finiteNumber(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber else { return nil }
        let result = number.doubleValue
        return result.isFinite ? result : nil
    }

    private static func stableID(_ source: String) -> UUID {
        let sourceIdentifier = source.components(separatedBy: "|").last ?? source
        if let originalID = UUID(uuidString: sourceIdentifier) { return originalID }
        let hash = SHA256.hash(data: Data(source.utf8))
        let bytes = Array(hash.prefix(16))
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let value = "\(hex.prefix(8))-\(hex.dropFirst(8).prefix(4))-\(hex.dropFirst(12).prefix(4))-\(hex.dropFirst(16).prefix(4))-\(hex.dropFirst(20).prefix(12))"
        return UUID(uuidString: value) ?? UUID()
    }

    private static func legacyDate(_ value: Any?) -> Date? {
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            guard raw.isFinite else { return nil }
            let seconds = abs(raw) > 1_000_000_000_000 ? raw / 1000 : raw
            guard abs(seconds) <= 8_000_000_000 else { return nil }
            return Date(timeIntervalSince1970: seconds)
        }
        guard let text = value as? String, text.count <= 80 else { return nil }
        if let date = ISO8601DateFormatter().date(from: text) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: text)
    }

    private static func deriveKey(passphrase: String, salt: Data) throws -> Data {
        var output = Data(count: kCCKeySizeAES256)
        let status = output.withUnsafeMutableBytes { outputBytes in
            passphrase.withCString { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes,
                        passphrase.utf8.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress!,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        600_000,
                        outputBytes.bindMemory(to: UInt8.self).baseAddress!,
                        output.count
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw ImportError.keyDerivationFailed }
        return output
    }

    enum ImportError: Error {
        case invalidBackup
        case invalidState
        case keyDerivationFailed
    }
}
