import Foundation

enum LifeArea: String, CaseIterable, Identifiable {
    case people = "People & plans", work = "Career & education", sources = "Research & shopping"
    case travel = "Trips & road travel", photo = "Photography business", files = "Documents & folders"
    case home = "Housing & vehicles"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .people: return "person.2"
        case .work: return "briefcase"
        case .sources: return "text.magnifyingglass"
        case .travel: return "map"
        case .photo: return "camera.aperture"
        case .files: return "folder"
        case .home: return "house"
        }
    }
    var kinds: [LifeKind] {
        switch self {
        case .people: return [.person,.checkIn,.conversation,.promise,.activity,.shared]
        case .work: return [.job,.resume,.training,.income]
        case .sources: return [.article,.price]
        case .travel: return [.trip,.stop,.ride,.stay,.expense]
        case .photo: return [.client,.shoot,.gear,.asset,.business]
        case .files: return [.document]
        case .home: return [.rent,.build,.material,.service,.oil,.drive,.vehiclePaper]
        }
    }
    var grouping: String {
        switch self {
        case .people: return "Person or social group"
        case .work: return "Career path or company"
        case .sources: return "Question or product"
        case .travel: return "Trip name"
        case .photo: return "Client or collection"
        case .files: return "Folder"
        case .home: return "Home, build or vehicle"
        }
    }
}

enum LifeKind: String, Codable, Identifiable {
    case person, checkIn, conversation, promise, activity, shared, job, resume, training, income
    case article, price, trip, stop, ride, stay, expense, client, shoot, gear, asset, business
    case document, rent, build, material, service, oil, drive, vehiclePaper
    var id: String { rawValue }
    struct Form {
        let label, date: String
        let details, numbers, states: [String]
        init(_ label:String,_ date:String,_ details:[String],_ numbers:[String] = [],_ states:[String] = ["Open","Done"]) {
            self.label = label; self.date = date; self.details = details; self.numbers = numbers; self.states = states
        }
    }
    var form: Form {
        switch self {
        case .person: return Form("Person & birthday","Birthday",["Connection","Interests","Favorite things","Contact preference"],["Gift limit"],["Close","Friend","Family","Colleague"])
        case .checkIn: return Form("Check-in","Reach out",["Last conversation","Question to ask","Preferred channel"])
        case .conversation: return Form("Conversation","Spoke on",["What happened","Their perspective","What I need","Next request"],[],["Remember","Follow up","Resolved"])
        case .promise: return Form("Commitment","Due",["Promised to","Deliverable","Next step"])
        case .activity: return Form("Group activity","Meet at",["Place","Guests","Plan","Backup plan"],["People","Group budget"],["Proposed","Confirmed","Done"])
        case .shared: return Form("Shared expense","Paid on",["Paid by","Participants"],["Amount","People"],["Outstanding","Settled"])
        case .job: return Form("Job application","Follow up",["Company","Contact","Required skills","My skills","Evidence of impact","Posting"],["Annual pay","Annual bonus","Annual commute"],["Interested","Applied","Interview","Offer","Accepted","Closed"])
        case .resume: return Form("Resume","Updated",["Contact","Target role","Profile","Experience","Skills","Education","Projects"],[],["Draft","Ready"])
        case .training: return Form("Certification & study","Exam or milestone",["Provider","Topics","Eligibility","Study plan","Next career step"],["Fee","Hours required","Hours per week"],["Research","Enrolled","Preparing","Certified"])
        case .income: return Form("Income target","Target date",["Role","Next milestone"],["Current annual","Target annual","Months left"])
        case .article: return Form("Article & evidence","Reviewed",["Publisher","Claim","Supporting passage","Caveats"],[],["Unverified","Assumption","Supported","Contradicted","Verified by me"])
        case .price: return Form("Product offer","Price checked",["Seller","Specifications","Warranty","Trade-offs"],["Price","Delivery","Tax","Units"],["Considering","Shortlisted","Bought","Rejected"])
        case .trip: return Form("Vacation plan","Departure",["Destination","Travelers","Priorities","Emergency plan"],["People","Days","Daily cost per person","Group budget"],["Planning","Booked","Done"])
        case .stop: return Form("Itinerary stop","Arrive",["Place","Address","Booking","What to do"],["Duration minutes","Group cost"],["Idea","Scheduled","Done"])
        case .ride: return Form("Transportation","Depart",["From","To","Carrier or route"],["Tickets total","Miles","Miles per gallon","Fuel per gallon","Tolls","Minutes"],["Option","Booked","Done"])
        case .stay: return Form("Lodging","Check in",["Address","Room details","Cancellation policy"],["Nightly rate","Nights","Rooms","Fees"],["Option","Booked","Done"])
        case .expense: return Form("Trip expense","Paid on",["Paid by","Category","Receipt"],["Amount"],["Paid","Reimbursed"])
        case .client: return Form("Client & invoice","Follow up",["Contact","Brief","Deliverables","Usage terms"],["Project fee","Received"],["Lead","Booked","In progress","Delivered","Closed"])
        case .shoot: return Form("Shoot concept","Shoot time",["Subject","Location","Mood","Light","Equipment","Shot list"],[],["Planning","Scheduled","Done"])
        case .gear: return Form("Equipment","Service date",["Serial or label","Location","Condition"],["Quantity","Replacement each"],["Available","Packed","On loan","Repair"])
        case .asset: return Form("Creative asset","Delivery",["File reference","Tags","Rights","Backup location"],[],["Raw","Editing","Approved","Delivered"])
        case .business: return Form("Photography business plan","Review",["Audience","Offer","Marketing channel","Growth action"],["Price per shoot","Cost per shoot","Monthly overhead","Monthly income goal","Shoots booked"])
        case .document: return Form("File & summary","Review",["Tags","Author","Version","Source location"],[],["Draft","Current","Archive"])
        case .rent: return Form("Rental option","Viewing",["Address","Lease terms","Requirements"],["Monthly rent","Utilities","Parking","Deposit","Gross monthly income","Other monthly costs"],["Considering","Viewing","Applied","Leased","Rejected"])
        case .build: return Form("Van or construction phase","Milestone",["Design","Dependencies","Safety checks","Next step"],["Project budget","Labor","Contingency percent"],["Planning","In progress","Blocked","Done"])
        case .material: return Form("Material","Needed by",["Supplier","Unit","Specification"],["Quantity","Cost per unit","Waste percent"],["Needed","Ordered","Received","Installed"])
        case .service,.oil: return Form(self == .oil ? "Oil change" : "Service & repair","Next service",["Vehicle","Symptoms","Mechanic findings","Work performed","Last service date"],["Service odometer","Interval miles","Parts","Labor"],["Planned","Booked","Completed"])
        case .drive: return Form("Mileage log","Drive date",["Start","End","Purpose"],["Start odometer","End odometer","Fuel cost"],["Personal","Business"])
        case .vehiclePaper: return Form("Vehicle document","Expires",["Vehicle","Issuer","File reference","Renewal steps"],[],["Current","Renewing","Expired"])
        }
    }
    var acceptsFile: Bool { [.document,.article,.vehiclePaper,.asset,.job,.training,.service,.client,.rent].contains(self) }
    var locationSearch: Bool { [.trip,.stay,.stop,.ride,.shoot,.rent,.activity].contains(self) }
}

struct LifeEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    let kind: LifeKind
    var title = "", group = "", notes = "", link = ""
    var date = Date()
    var state: String
    var fields = [String:String]()
    var attachment: String?
    init(_ kind: LifeKind, group:String = "") {
        self.kind = kind; self.group = group; state = kind.form.states[0]
    }
    subscript(_ key:String) -> String {
        get { fields[key] ?? "" }
        set { fields[key] = newValue }
    }
    var scheduled: Date {
        guard kind == .person else { return date }
        let cal = Calendar.current
        var parts = cal.dateComponents([.month,.day],from:date)
        parts.hour = 9
        return cal.nextDate(after:Date.now,matching:parts,matchingPolicy:.nextTimePreservingSmallerComponents) ?? date
    }
    func n(_ key:String,_ fallback:Double = 0) -> Double {
        let raw = self[key].trimmingCharacters(in:.whitespaces)
        guard !raw.isEmpty else { return fallback }
        let normalized = Locale.current.decimalSeparator == "," ? raw.replacingOccurrences(of:",",with:".") : raw
        guard let value = Double(normalized), value.isFinite, (0...1_000_000_000).contains(value) else { return fallback }
        return value
    }
    var validation: String? {
        if title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { return "Add a title." }
        if title.count > 150 || group.count > 100 || notes.utf8.count > 150_000 || fields.values.reduce(0,{$0 + $1.utf8.count}) > 80_000 { return "Shorten the title, folder, notes or fields before saving." }
        for key in kind.form.numbers where !self[key].isEmpty {
            let v = n(key,-1)
            if v < 0 { return "Use a number from 0 to one billion without currency symbols or grouping separators for \(key)." }
            if ["People","Days","Rooms","Nights","Units"].contains(key) && (v < 1 || v.rounded() != v) { return "Use a positive whole number for \(key)." }
        }
        if kind == .drive && n("End odometer") < n("Start odometer") { return "End odometer must be at least the start reading." }
        if kind == .ride && n("Miles") > 0 && n("Fuel per gallon") > 0 && n("Miles per gallon") == 0 { return "Enter fuel efficiency to calculate gas cost." }
        if !link.isEmpty && sourceURL == nil { return "Enter an HTTPS source without credentials." }
        return nil
    }
    var sourceURL: URL? {
        guard let url = URL(string:link), url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
    var cost:Double {
        switch kind {
        case .job: return n("Annual pay")+n("Annual bonus")-n("Annual commute")
        case .price: return n("Price")+n("Tax")+n("Delivery")
        case .trip: return n("People",1)*n("Days",1)*n("Daily cost per person")
        case .ride: return n("Tickets total")+n("Tolls")+(n("Miles per gallon") > 0 ? n("Miles")/n("Miles per gallon")*n("Fuel per gallon") : 0)
        case .stay: return n("Nightly rate")*n("Nights",1)*n("Rooms",1)+n("Fees")
        case .stop: return n("Group cost")
        case .gear: return n("Quantity",1)*n("Replacement each")
        case .client: return n("Project fee")-n("Received")
        case .rent: return n("Monthly rent")+n("Utilities")+n("Parking")
        case .material: return n("Quantity")*(1+n("Waste percent")/100)*n("Cost per unit")
        case .service,.oil: return n("Parts")+n("Labor")
        case .drive: return n("End odometer")-n("Start odometer")
        case .income: return n("Target annual")-n("Current annual")
        default: return n("Amount")
        }
    }
    static func cash(_ value:Double) -> String { value.formatted(.currency(code:Locale.current.currency?.identifier ?? "USD")) }
    static func decimal(_ value:Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) }
    var measure: String? {
        let money = Self.cash(cost)
        switch kind {
        case .job: return "\(money) annual pay including bonus, less commute"
        case .shared,.activity:
            let total = kind == .activity ? n("Group budget") : cost
            return "\(Self.cash(total)) total • \(Self.cash(total/max(1,n("People",1)))) each"
        case .price: return "\(money) delivered • \(Self.cash(cost/max(1,n("Units",1)))) per unit"
        case .stay,.ride,.trip,.stop,.expense,.material: return money
        case .client: return "\(money) balance"
        case .gear: return "\(money) replacement"
        case .service,.oil: return "\(money) • next at \(Self.decimal(n("Service odometer")+n("Interval miles"))) mi"
        case .drive: return "\(Self.decimal(cost)) mi"
        case .income: return "\(money) annual gap • \(Self.cash(cost/12)) monthly gap"
        case .training: return n("Hours per week") > 0 ? "\(Self.decimal(ceil(n("Hours required")/n("Hours per week")))) weeks of study" : nil
        case .rent:
            let ratio = n("Gross monthly income") > 0 ? " • \(Self.decimal(100*cost/n("Gross monthly income")))% of gross income" : ""
            return "\(money) monthly" + ratio + "\n\(Self.cash(cost+n("Deposit"))) upfront with deposit • \(Self.cash(n("Gross monthly income")-cost-n("Other monthly costs"))) gross remaining before tax"
        case .business:
            let margin = n("Price per shoot")-n("Cost per shoot")
            guard margin > 0 else { return "Set the price above the variable shoot cost to cover overhead." }
            return "\(Self.cash(margin)) per shoot before overhead • \(Self.decimal(ceil((n("Monthly overhead")+n("Monthly income goal"))/margin))) shoots to meet goal • \(Self.cash(margin*n("Shoots booked")-n("Monthly overhead"))) projected before tax"
        default: return nil
        }
    }
    var summary:String {
        var lines = [title,group,kind.form.label + " • " + state,kind.form.date + " • " + date.formatted()]
        for key in kind.form.details + kind.form.numbers where !self[key].isEmpty { lines.append(key + " • " + self[key]) }
        lines += [measure ?? "",notes,link,attachment ?? ""]
        return lines.filter { !$0.isEmpty }.joined(separator:"\n")
    }
}

/// Local extraction for every Life project schema. Only form values are
/// accepted. Imported strings never become URLs, actions, settings or grants.
struct LifeProjectDraft {
    let original:LifeEntry
    var keys:[String] { ["Title"] + original.kind.form.details + original.kind.form.numbers }
    var missing:[String] { keys.filter { value($0,in:original).isEmpty } }
    private func value(_ key:String,in entry:LifeEntry) -> String {
        key == "Title" ? entry.title : entry[key]
    }
    func extract(_ input:String) -> (values:[String:String],conflicts:Set<String>) {
        var values = [String:String]()
        var conflicts = Set<String>()
        let available = missing
        for line in input.prefix(100_000).split(whereSeparator:{$0.isNewline}) {
            guard let split = line.firstIndex(where:{ $0 == ":" || $0 == "=" || $0 == "\t" }) else { continue }
            let label = line[..<split].trimmingCharacters(in:.whitespaces)
            guard let key = available.first(where:{ $0.caseInsensitiveCompare(label) == .orderedSame }),
                  !conflicts.contains(key) else { continue }
            let raw = line[line.index(after:split)...].trimmingCharacters(in:.whitespaces)
            guard !raw.isEmpty else { continue }
            if let prior = values[key],prior != raw { conflicts.insert(key); values[key] = nil }
            else { values[key] = raw }
        }
        return (values,conflicts)
    }
    enum Issue:LocalizedError {
        case stale, invalid(String)
        var errorDescription:String? {
            switch self {
            case .stale:return "The draft changed. Start a new review."
            case .invalid(let text):return text
            }
        }
    }
    func applying(_ edits:[String:String],to current:LifeEntry) throws -> LifeEntry {
        guard original == current else { throw Issue.stale }
        var result = current
        let allowed = Set(missing)
        for (key,value) in edits {
            let raw = value.trimmingCharacters(in:.whitespacesAndNewlines)
            guard allowed.contains(key),!raw.isEmpty else { throw Issue.stale }
            if key == "Title" { result.title = raw }
            else { result[key] = raw }
        }
        if let issue = result.validation { throw Issue.invalid(issue) }
        return result
    }
}
