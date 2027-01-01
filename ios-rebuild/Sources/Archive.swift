import Foundation
import SwiftData
import UniformTypeIdentifiers
import CommonCrypto
import CryptoKit

struct CompassArchive: Decodable, Sendable {
    struct TaskRow: Decodable, Sendable { let id: UUID; let title, date: String; let done: Bool }
    struct Goal: Decodable, Sendable {
        let id: UUID
        let title: String
        let progress,target: Double
        let date: String?
        var nativeCounts:(target:Int,achieved:Int)? {
            guard let target = Int(exactly:target), (1...1_000_000_000).contains(target),
                  let achieved = Int(exactly:progress), (0...1_000_000_000).contains(achieved) else { return nil }
            return (target,achieved)
        }
    }
    struct Memo: Decodable, Sendable { let id: UUID; let title,text: String }
    struct Extra: Decodable, Sendable { let memories: [Memo]? }
    let v: Int
    struct Log: Decodable, Sendable {
        let id, type, date: String
        let note, category, focus: String?
        let amount, calories, carbs, fat, stress, energy: Double?
    }
    struct Bill: Decodable, Sendable {
        let id, title, date: String
        let paidDate, category, `repeat`: String?
        let amount: Double
        let anchor: Int?
        let actualPaid: Double?
        let paid: Bool?
    }
    struct Message: Decodable, Sendable { let role, text: String }
    let logs: [Log]?
    let bills: [Bill]?
    let chat: [Message]?
    let tasks: [TaskRow]
    let goals: [Goal]
    let compass: Extra?
    private struct Box: Decodable { let v: Int; let salt,iv,data: Data }

    static func open(_ encrypted: Data, password: String) throws -> CompassArchive {
        let decoder = JSONDecoder()
        let box = try decoder.decode(Box.self,from:encrypted)
        guard box.v == 1, box.salt.count == 16, box.iv.count == 12, box.data.count >= 16,
              !password.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        var bytes = [UInt8](repeating:0,count:32)
        defer { bytes.withUnsafeMutableBytes { raw in _ = raw.initializeMemory(as: UInt8.self, repeating: 0) } }
        let result = password.withCString { pass in
            box.salt.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),pass,password.utf8.count,
                                      raw.bindMemory(to:UInt8.self).baseAddress,box.salt.count,
                                      CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),600_000,&bytes,32)
            }
        }
        guard result == kCCSuccess else { throw CocoaError(.fileReadCorruptFile) }
        let sealed = try AES.GCM.SealedBox(combined:box.iv + box.data)
        let clear = try AES.GCM.open(sealed,using:SymmetricKey(data:bytes))
        let snapshot = try decoder.decode(Self.self,from:clear)
        try snapshot.validateIdentifiers()
        return snapshot
    }

    func validateIdentifiers() throws {
        let logIDs = (logs ?? []).map(\.id), billIDs = (bills ?? []).map(\.id)
        let memoIDs = (compass?.memories ?? []).map(\.id)
        guard v == 1, Set(tasks.map(\.id)).count == tasks.count,
              Set(goals.map(\.id)).count == goals.count, Set(memoIDs).count == memoIDs.count,
              Set(logIDs).count == logIDs.count, Set(billIDs).count == billIDs.count,
              !logIDs.contains(""), !billIDs.contains("") else { throw CocoaError(.fileReadCorruptFile) }
    }

    @MainActor func insert(into container: ModelContainer,
                           beforeSave: ((ModelContext,Set<UUID>,Set<UUID>) throws -> Int)? = nil,
                           extras: ((ModelContext) throws -> Int)? = nil) throws -> Int {
        try validateIdentifiers()
        var newGoals = Set<UUID>(), newMemories = Set<UUID>()
        let db = ModelContext(container)
        db.autosaveEnabled = false
        var taskIDs = Set(try db.fetch(FetchDescriptor<CompassTask>()).map(\.id))
        var goalIDs = Set(try db.fetch(FetchDescriptor<CompassGoal>()).map(\.id))
        var memoIDs = Set(try db.fetch(FetchDescriptor<CompassMemory>()).map(\.id))
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.calendar = Calendar(identifier:.gregorian)
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.isLenient = false
        var added = 0
        for row in tasks where taskIDs.insert(row.id).inserted {
            guard let day = fmt.date(from:row.date), fmt.string(from:day) == row.date else { throw CocoaError(.fileReadCorruptFile) }
            let due = Calendar.current.date(bySettingHour: 9,minute:0,second:0,of:day) ?? day
            db.insert(CompassTask(id:row.id,title:row.title,dueDate:due,isComplete:row.done,updatedAt:Date(timeIntervalSince1970:0)))
            added += 1
        }
        for row in goals where goalIDs.insert(row.id).inserted {
            newGoals.insert(row.id)
            let detail = "\(row.progress) / \(row.target) " + (row.date ?? "")
            db.insert(CompassGoal(id:row.id,title:row.title,detail:detail,isComplete:row.target > 0 && row.progress >= row.target,updatedAt:Date(timeIntervalSince1970:0)))
            added += 1
        }
        for row in compass?.memories ?? [] where memoIDs.insert(row.id).inserted {
            newMemories.insert(row.id)
            db.insert(CompassMemory(id:row.id,title:row.title,content:row.text,updatedAt:Date(timeIntervalSince1970:0)))
            added += 1
        }
        added += try extras?(db) ?? 0
        added += try beforeSave?(db,newGoals,newMemories) ?? 0
        try db.save()
        return added
    }
}

