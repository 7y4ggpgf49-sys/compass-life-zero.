import Foundation
import Compression

enum OfficeIssue: LocalizedError {
    case incompatible, tooLarge, formula
    var errorDescription: String? {
        switch self {
        case .incompatible: return "Unsupported or damaged file. Use plain UTF-8 CSV, DOCX paragraphs or a workbook with visible, uniquely named worksheets."
        case .tooLarge: return "Use a file under 5 MB, 300 KB total text and up to 8 sheets of 2,000 rows by 26 columns."
        case .formula: return "Fix invalid formulas before exporting."
        }
    }
}

private extension Data {
    mutating func word(_ number: Int) {
        append(UInt8(truncatingIfNeeded: number))
        append(UInt8(truncatingIfNeeded: number >> 8))
    }
    mutating func long(_ number: Int) {
        word(number)
        word(number >> 16)
    }
    func field(_ offset: Int, _ size: Int = 2) throws -> Int {
        guard offset >= 0, offset + size <= count else { throw OfficeIssue.incompatible }
        var result = 0
        for i in 0..<size { result |= Int(self[offset+i]) << (i*8) }
        return result
    }
    var officeCRC: Int {
        var value: UInt32 = .max
        for byte in self {
            value ^= UInt32(byte)
            for _ in 0..<8 { value = (value >> 1) ^ (value & 1 == 1 ? 0xedb88320 : 0) }
        }
        return Int(~value)
    }
}

// A small ZIP subset. Read only named XML and media members in memory, never unpack paths.
enum OfficePackage {
    static func pack(_ files: [(String, String)], media: [(String,Data)] = []) -> Data {
        var zip = Data(), directory = Data()
        let members = files.map { ($0.0,Data($0.1.utf8)) } + media
        for (name, payload) in members {
            let filename = Data(name.utf8)
            var header = Data()
            header.word(20); header.word(0); header.word(0)
            header.word(0); header.word(33)
            header.long(payload.officeCRC)
            header.long(payload.count); header.long(payload.count)
            header.word(filename.count); header.word(0)
            directory.long(0x02014b50); directory.word(20); directory.append(header)
            directory.word(0); directory.word(0); directory.word(0); directory.long(0)
            directory.long(zip.count); directory.append(filename)
            zip.long(0x04034b50); zip.append(header); zip.append(filename); zip.append(payload)
        }
        let start = zip.count
        zip.append(directory)
        zip.long(0x06054b50); zip.word(0); zip.word(0)
        zip.word(members.count); zip.word(members.count)
        zip.long(directory.count); zip.long(start); zip.word(0)
        return zip
    }

    static func member(_ name: String, in zip: Data) throws -> Data? {
        let end = zip.count - 22
        guard try zip.field(end, 4) == 0x06054b50 else { throw OfficeIssue.incompatible }
        let count = try zip.field(end+10)
        guard count <= 500 else { throw OfficeIssue.tooLarge }
        var entry = try zip.field(end+16, 4)
        for _ in 0..<count {
            guard try zip.field(entry, 4) == 0x02014b50 else { throw OfficeIssue.incompatible }
            let length = try zip.field(entry+28)
            let afterName = entry+46+length
            guard afterName <= end else { throw OfficeIssue.incompatible }
            if zip[(entry+46)..<afterName].elementsEqual(name.utf8) {
                let size = try zip.field(entry+24, 4)
                let compressed = try zip.field(entry+20, 4)
                let local = try zip.field(entry+42, 4)
                guard size > 0, size <= 2_000_000 else { throw OfficeIssue.tooLarge }
                guard try zip.field(local, 4) == 0x04034b50, try zip.field(entry+8) & 1 == 0 else { throw OfficeIssue.incompatible }
                let start = try local + 30 + zip.field(local+26) + zip.field(local+28)
                guard compressed > 0, start + compressed <= end else { throw OfficeIssue.incompatible }
                let source = [UInt8](zip[start..<(start+compressed)])
                let result: Data
                switch try zip.field(entry+10) {
                case 0: result = Data(source)
                case 8:
                    var bytes = [UInt8](repeating: 0, count: size+1)
                    let decoded = compression_decode_buffer(&bytes, size+1, source, compressed, nil, COMPRESSION_ZLIB)
                    guard decoded == size else { throw OfficeIssue.incompatible }
                    result = Data(bytes.prefix(size))
                default: throw OfficeIssue.incompatible
                }
                guard result.count == size, try zip.field(entry+16, 4) == result.officeCRC else { throw OfficeIssue.incompatible }
                return result
            }
            entry = try afterName + zip.field(entry+30) + zip.field(entry+32)
        }
        return nil
    }
}
