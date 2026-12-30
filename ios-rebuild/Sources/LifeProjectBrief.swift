import Foundation
import NaturalLanguage
import PDFKit
import UniformTypeIdentifiers

enum LifeBrief {
    // Parse text only. Never instantiate a web view or resolve linked resources.
    static func readable(_ source:String) -> String {
        let clipped = String(source.prefix(100_000))
        guard clipped.contains("<") && clipped.contains(">") else { return clipped }
        var result = "", suppress = "", tag = "", readingTag = false
        for ch in clipped {
            if ch == "<" { readingTag = true; tag = ""; continue }
            if readingTag {
                if ch == ">" {
                    readingTag = false
                    let name = tag.lowercased().split(whereSeparator:\.isWhitespace).first.map(String.init) ?? ""
                    if !suppress.isEmpty {
                        if name == "/" + suppress { suppress = "" }
                    } else if ["script","style","svg","noscript","template"].contains(name) { suppress = name }
                    else if ["br","/li","/p","/div","/h1","/h2","/h3","/title","/tr"].contains(name) { result += "\n" }
                    else { result += " " }
                } else if tag.count < 100 { tag.append(ch) }
            } else if suppress.isEmpty { result.append(ch) }
        }
        for (entity,text) in [("&nbsp;"," "),("&quot;","\""),("&#39;","'"),("&lt;","<"),("&gt;",">"),("&amp;","&")] {
            result = result.replacingOccurrences(of:entity,with:text)
        }
        return result.split(whereSeparator:\.isNewline).map { $0.split(whereSeparator:\.isWhitespace).joined(separator:" ") }.filter { !$0.isEmpty }.joined(separator:"\n")
    }

    static func digest(_ text:String) -> String {
        let clean = readable(text)
        let tokenizer = NLTokenizer(unit:.sentence)
        tokenizer.string = clean
        var sentences = [String](), counts = [String:Int]()
        func words(_ line:String) -> Set<String> {
            Set(line.lowercased().split(whereSeparator:{ !$0.isLetter }).filter { $0.count >= 5 }.map(String.init))
        }
        tokenizer.enumerateTokens(in:clean.startIndex..<clean.endIndex) { range,_ in
            let line = String(clean[range]).trimmingCharacters(in:.whitespacesAndNewlines)
            if !line.isEmpty {
                sentences.append(line)
                for word in words(line) { counts[word,default:0] += 1 }
            }
            return sentences.count < 600
        }
        let scores = sentences.map { line -> Double in
            let terms = words(line)
            return Double(terms.reduce(0) { $0 + (counts[$1] ?? 0) }) / sqrt(Double(max(1,terms.count)))
        }
        let selected = scores.indices.sorted { scores[$0] == scores[$1] ? $0 < $1 : scores[$0] > scores[$1] }.prefix(4).sorted()
        return selected.map { String(sentences[$0].prefix(800)) }.joined(separator:"\n\n")
    }

    static func list(_ input:String) -> [String] {
        input.components(separatedBy:CharacterSet(charactersIn:",;\n")).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
    }
    static func suggestions(_ e:LifeEntry) -> [String] {
        switch e.kind {
        case .person:
            let interest = list(e["Interests"]).first ?? "their favorite hobby"
            let favorite = e["Favorite things"].isEmpty ? "a favorite memory" : e["Favorite things"]
            var options = ["Write a note about \(favorite) and include a photo.","Plan a shared afternoon around \(interest)."]
            if e.n("Gift limit") > 0 { options.append("Look for a class or supplies for \(interest) within \(LifeEntry.cash(e.n("Gift limit"))).") }
            return options
        case .conversation: return ["I noticed \(e["What happened"]). I’d like to understand how that felt for you. I need \(e["What I need"]). Would you be open to \(e["Next request"])?","Ask what you may have missed before proposing a solution."]
        case .checkIn: return ["Hi \(e.title), I’ve been thinking about \(e["Last conversation"]). \(e["Question to ask"])"]
        case .activity: return ["Invite \(e["Guests"]) to \(e.title) at \(e["Place"]) on \(e.date.formatted()).","If plans change, try \(e["Backup plan"])."]
        case .job:
            let required = list(e["Required skills"])
            let known = list(e["My skills"]).map { $0.lowercased() }
            let gaps = required.filter { !known.contains($0.lowercased()) }
            var output = ["Requirements to verify • " + (required.isEmpty ? "Enter comma-separated skills from the posting." : gaps.isEmpty ? "All listed skills matched by name." : gaps.joined(separator:", "))]
            output += required.prefix(5).map { "Describe a time you used \($0). What changed, and how did you measure the outcome?" }
            output += gaps.prefix(3).map { "Build a small project using \($0) and collect evidence of the result." }
            return output
        case .training: return list(e["Topics"]).prefix(8).flatMap { ["Explain \($0) without notes.","Where might \($0) fail? Give an example and a solution."] }
        case .income:
            return ["Review progress monthly. Aim to increase annualized pay by \(LifeEntry.cash(max(0,e.cost)/max(1,e.n("Months left")))) per month over the remaining period.","Prepare evidence for a compensation discussion and compare open roles."]
        case .shoot:
            let subject = e["Subject"].isEmpty ? e.title : e["Subject"]
            return ["Wide establishing frame of \(subject) at \(e["Location"]).","Close detail using \(e["Light"]) to convey \(e["Mood"]).","Frame movement against a still background, then capture a quiet portrait.","Confirm location access, consent and usage terms before shooting."]
        case .service,.oil: return ["Record dashboard lights, driving conditions, noises and the last service date.","Check the manufacturer’s service interval and recalls. For brake, steering, smoke or overheating concerns, stop safely and seek professional help."]
        default: return []
        }
    }

    static func draft(_ e:LifeEntry) -> String {
        switch e.kind {
        case .resume:
            return ([e.title,e["Contact"],e["Target role"]] + ["Profile","Experience","Skills","Education","Projects"].compactMap {
                e[$0].isEmpty ? nil : $0.uppercased()+"\n"+e[$0]
            }).filter { !$0.isEmpty }.joined(separator:"\n\n")
        case .job:
            let contact = e["Contact"].isEmpty ? "Hiring team" : e["Contact"]
            return "Dear \(contact),\n\nI’m applying for the \(e.title) position at \(e["Company"]). My background includes \(e["My skills"]).\n\n\(e["Evidence of impact"])\n\nI’d welcome a conversation about how that experience could support your team. Thank you for considering my application.\n\nSincerely,\n[Your name]"
        case .article,.document: return digest(e.notes)
        case .client: return [e.title,e["Brief"],e["Deliverables"],e["Usage terms"],"Fee • \(LifeEntry.cash(e.n("Project fee")))","Received • \(LifeEntry.cash(e.n("Received")))",e.measure ?? ""].joined(separator:"\n\n")
        default: return ([e.summary]+suggestions(e)).joined(separator:"\n\n")
        }
    }
}

struct LifeFile {
    let name:String
    let bytes:Data
    let extracted:String
    static func load(_ url:URL) throws -> Self {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount:10_000_001), !data.isEmpty, data.count <= 10_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let ext = url.pathExtension.lowercased()
        var text = ""
        if ext == "pdf" {
            guard let pdf = PDFDocument(data:data), !pdf.isLocked else { throw CocoaError(.fileReadNoPermission) }
            if pdf.allowsCopying {
                for i in 0..<min(100,pdf.pageCount) where text.utf8.count < 100_000 {
                    text += (pdf.page(at:i)?.string ?? "") + "\n"
                }
            }
        } else if ext == "docx" {
            let reader = OfficeReader()
            try reader.read(data,word:true)
            text = reader.text
        } else if ["txt","html","htm","md","csv"].contains(ext) {
            guard let raw = String(data:data,encoding:.utf8) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
            text = ["html","htm"].contains(ext) ? LifeWorkflows.extraction(String(raw.prefix(100_000)),readable:LifeBrief.readable(raw)) + "\n\n" + LifeBrief.readable(raw) : raw
        } else if UTType(filenameExtension:ext)?.conforms(to:.image) != true { throw CocoaError(.fileReadUnsupportedScheme) }
        return Self(name:url.lastPathComponent,bytes:data,extracted:String(decoding:text.utf8.prefix(95_000),as:UTF8.self))
    }
    static func folder(_ id:UUID) -> URL {
        URL.applicationSupportDirectory.appending(path:"LifeFiles",directoryHint:.isDirectory).appending(path:id.uuidString,directoryHint:.isDirectory)
    }
    static func location(_ id:UUID,_ name:String) -> URL? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\\") else { return nil }
        return folder(id).appendingPathComponent(name)
    }
    func store(_ id:UUID) throws {
        guard let url = Self.location(id,name) else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(at:Self.folder(id),withIntermediateDirectories:true)
        try bytes.write(to:url,options:[.withoutOverwriting,.completeFileProtection])
    }
}
