import Foundation

enum LifeWorkflows {
    static func matches(_ pattern:String,_ input:String,group:Int = 0,limit:Int = 12) -> [String] {
        guard let regex = try? NSRegularExpression(pattern:pattern,options:[.caseInsensitive]) else { return [] }
        let text = String(input.prefix(100_000))
        return regex.matches(in:text,range:NSRange(text.startIndex...,in:text)).prefix(limit).compactMap {
            guard group < $0.numberOfRanges, let range = Range($0.range(at:group),in:text) else { return nil }
            return String(text[range]).trimmingCharacters(in:.whitespacesAndNewlines)
        }
    }
    static func parts(_ text:String) -> [String] {
        text.components(separatedBy:CharacterSet(charactersIn:",;\n")).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
    }
    static func sentences(_ text:String) -> [String] {
        String(text.prefix(40_000)).replacingOccurrences(of:#"[.!?]\s+"#,with:"\n",options:.regularExpression)
            .split(whereSeparator:\.isNewline).map { String($0.prefix(350)).trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
    }
    static func job(_ e:LifeEntry,posting:String) -> String {
        let lines = sentences(posting)
        let requirements = lines.filter { $0.range(of:#"\b(must|require[ds]?|minimum|essential|mandatory|eligible|years?|degree|licen[cs]e|certified|clearance)\b"#,options:[.caseInsensitive,.regularExpression]) != nil }
        let preferred = lines.filter { $0.range(of:#"\b(preferred|plus|bonus|ideally|desirable|nice to have)\b"#,options:[.caseInsensitive,.regularExpression]) != nil }
        let common = ["Excel","SQL","Python","JavaScript","Swift","Project management","CPR","CDL","First aid","Bilingual","Sales","Customer service","AWS","AutoCAD","Photoshop","Lightroom","QuickBooks","Leadership","Communication","Budgeting","Management"]
        let candidates = parts(e["Required skills"]) + common.filter { term in
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for:term) + "\\b"
            return posting.range(of:pattern,options:[.caseInsensitive,.regularExpression]) != nil
        }
        let required = Set(candidates.map { $0.lowercased() })
        let own = Set(parts(e["My skills"]).map { $0.lowercased() })
        let missing = required.subtracting(own).sorted()
        var out = ["Skill keywords matched • \(required.intersection(own).count) of \(required.count)"]
        if !missing.isEmpty { out += ["Missing or differently worded • "+missing.joined(separator:", ")] }
        out += ["Possible requirements"] + Array(requirements.filter { !preferred.contains($0) }.prefix(6))
        out += ["Preferences"] + Array(preferred.prefix(4))
        out += ["Questions to ask"] + missing.prefix(3).map { "What level of \($0) is expected in the first three months?" }
        out.append("Review the original posting. Keyword matches cannot establish eligibility.")
        return out.joined(separator:"\n")
    }
    static func gifts(_ e:LifeEntry,occasion:String) -> String {
        let interests = parts(e["Interests"] + "," + e["Favorite things"])
        let options = interests.isEmpty ? ["a favorite shared memory"] : Array(interests.prefix(5))
        let amount = e.n("Gift limit")
        var results = ["\(occasion) for \(e.title) • " + (amount > 0 ? LifeEntry.cash(amount)+" limit" : "No-cost ideas")]
        for item in options {
            let theme = item.lowercased()
            let pair: (String,String)
            if ["photo","camera","art","draw"].contains(where:{ theme.contains($0) }) { pair = ("Plan a photo walk and make a digital album","Print a favorite image for a small frame") }
            else if ["coffee","food","cook","bake","tea"].contains(where:{ theme.contains($0) }) { pair = ("Compile family recipes and cook together","Build a tasting kit with a handwritten menu") }
            else if ["book","read","poetry"].contains(where:{ theme.contains($0) }) { pair = ("Record a reading of a favorite poem","Choose a used edition and tuck in a personal note") }
            else if ["run","hik","outdoor","sport","camp"].contains(where:{ theme.contains($0) }) { pair = ("Map a scenic route and offer to join","Put together a trail snack pack") }
            else { pair = ("Make a personal guide to free activities","Find a small accessory or voucher") }
            results.append("\(item) • \(pair.0).")
            if amount >= 5 { results.append("\(pair.1) for \(item), aiming under \(LifeEntry.cash(amount*0.9)) to leave a buffer.") }
        }
        return results.joined(separator:"\n")
    }
    static func communication(_ entry:LifeEntry,related:[LifeEntry],tone:String) -> String {
        let previous = related.filter { $0.id != entry.id && $0.group == entry.group && !entry.group.isEmpty }.sorted { $0.date > $1.date }
        let contact = entry.kind == .person ? entry : previous.first(where:{ $0.kind == .person })
        let prior = previous.first { $0.kind == .conversation }
        let obligation = previous.first { $0.kind == .promise && $0.state != "Done" }
        let name = contact?.title ?? (entry.kind == .checkIn ? entry.title : "")
        var message = [name.isEmpty ? "Hello," : "Hi \(name),"]
        let context = [entry["What happened"],entry["Last conversation"],prior?["What happened"] ?? ""].first { !$0.isEmpty }
        if tone == "Repair" { message.append("I want to understand your experience before we decide what to do next.") }
        if let context { message.append("I’ve been thinking about \(context).") }
        if !entry["Their perspective"].isEmpty { message.append("I heard that \(entry["Their perspective"]). Did I understand that correctly?") }
        if !entry["What I need"].isEmpty { message.append("I need \(entry["What I need"]).") }
        if let obligation { message.append("I also owe you an update on \(obligation.title), due \(obligation.date.formatted(date:.abbreviated,time:.omitted)).") }
        let ask = [entry["Next request"],entry["Question to ask"]].first { !$0.isEmpty }
        if let ask { message.append(ask.hasSuffix("?") ? ask : "Would you be open to \(ask)?") }
        else { message.append(tone == "Direct" ? "When can we talk?" : "How are things on your end?") }
        if tone == "Warm" { message.append("I appreciate you making time for this.") }
        return message.joined(separator:" ")
    }
    static func assessment(_ claim:String,evidence:[LifeEntry]) -> String {
        let key = claim.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return "Enter a claim to compare." }
        let cited = evidence.filter { $0.kind == .article && $0["Claim"].trimmingCharacters(in:.whitespacesAndNewlines).lowercased() == key && !$0["Supporting passage"].isEmpty && $0.sourceURL != nil }
        if cited.contains(where:{ $0.state == "Contradicted" }) { return "Contested • conflicting evidence needs review" }
        if cited.contains(where:{ $0.state == "Verified by me" }) { return "User verified • cited passage on file" }
        if key.range(of:#"\b(assume|assuming|likely|might|expect|predict|presume|probably|possibly|should|could|may|will)\b"#,options:.regularExpression) != nil {
            return "Possible assumption or prediction"
        }
        let hosts = Set(cited.filter { $0.state == "Supported" }.compactMap { $0.sourceURL?.host?.lowercased() })
        if hosts.count > 1 { return "Corroboration candidate • \(hosts.count) domains, check independence" }
        return hosts.isEmpty ? "Unverified • no matching support recorded" : "Single-domain support • needs review"
    }
    static func vehicle(_ symptoms:String) -> String {
        let text = symptoms.lowercased()
        let codes = matches(#"\b[PBCU][0-3][A-F0-9]{3}\b"#,text).map { $0.uppercased() }
        var notes = [String]()
        if ["brak","steer","overheat","smoke","burning","fuel smell","gas smell","oil pressure","flashing","tire blowout","stall"].contains(where:{ text.contains($0) }) {
            notes.append("Potential safety issue. Pull over safely and arrange professional help. Avoid further driving. Call emergency services if there is immediate danger.")
        }
        let topics = [("P03","misfire or ignition"),("P04","emissions controls"),("P01","air or fuel metering"),("P07","transmission"),("C","chassis"),("B","body electronics"),("U","network communication")]
        for code in Set(codes).sorted() {
            let topic = topics.first { code.hasPrefix($0.0) }?.1 ?? "manufacturer-specific system"
            notes.append("\(code) • Ask the technician to confirm the code definition and test the \(topic) system.")
        }
        if text.contains("start") { notes.append("Report whether the engine cranks, clicks, or stays silent and whether lights dim. Ask for battery and charging-system tests.") }
        if text.contains("vibrat") || text.contains("shak") { notes.append("Describe when the shaking started, road speed, wheel impact and braking changes. Ask for tire, wheel and suspension inspection.") }
        if text.contains("leak") { notes.append("Record where the fluid appeared. Avoid contact with unknown fluids and keep away from hot components.") }
        notes.append("Record mileage, warning lights, recent service and symptom timing. A code or model recall cannot diagnose this vehicle or establish VIN coverage.")
        return notes.joined(separator:"\n\n")
    }
    static func dollars(_ text:String) -> Double? {
        guard let amount = matches(#"(?<![A-Za-z])(?:US\$|\$|USD\s*)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,8})(?:\.[0-9]{1,2})?(?![\d,.]\d)"#,text,limit:1).first else { return nil }
        return Double(amount.filter { $0.isNumber || $0 == "." })
    }
    static func extraction(_ html:String,readable:String) -> String {
        let cleaned = html.replacingOccurrences(of:#"(?is)<(script|style|template|noscript)\b[^>]*>.*?</\1\s*>"#,with:" ",options:.regularExpression)
        let heads = matches(#"(?s)<(?:title|h[1-4])\b[^>]*>(.{1,400}?)</(?:title|h[1-4])>"#,cleaned,group:1)
            .map { $0.replacingOccurrences(of:"<[^>]+>",with:"",options:.regularExpression) }
        let links = matches(#"\bhref\s*=\s*["'](https://[^"'\s]{1,500})["']"#,cleaned,group:1).filter { raw in
            guard let u = URL(string:raw) else { return false }
            return u.host != nil && u.user == nil && u.password == nil
        }
        let dates = matches(#"\b(?:20\d\d[-/]\d{1,2}[-/]\d{1,2}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* \d{1,2},? 20\d\d)\b"#,readable)
        let prices = matches(#"[$€£]\s*\d[\d,.]*"#,readable)
        var lines = [String]()
        for (key,values) in [("Headings",heads),("Dates",dates),("Price mentions",prices),("External references",links)] where !values.isEmpty {
            lines.append(key+"\n"+values.joined(separator:"\n"))
        }
        lines.append("Text excerpt\n"+String(readable.prefix(5000)))
        return lines.joined(separator:"\n\n")
    }
}
