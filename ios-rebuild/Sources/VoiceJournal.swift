import Foundation

enum VoiceJournal {
    static func parse(_ input: String) -> SpokenAction? {
        let text = input.lowercased()
        let patterns: [(String,String)] = [
            (#"^(?:i )?(?:drank|log|record) (\d+) (?:oz|ounces?)(?: of)? water$"#,"Water (oz)"),
            (#"^(?:log|record) (\d+) (?:g|grams?)(?: of)? protein$"#,"Protein (g)"),
            (#"^(?:log|record) (\d+) minutes?(?: of)? (?:training|exercise|workout)$"#,"Training (min)"),
            (#"^(?:i )?(?:spent|log expense|record expense) \$?(\d+(?:\.\d{1,2})?)(?: dollars?)?(?: (?:on |for )?(.+))?$"#,"Expense"),
            (#"^(?:i )?(?:earned|log income|record income) \$?(\d+(?:\.\d{1,2})?)(?: dollars?)?(?: (?:from )?(.+))?$"#,"Income")
        ]
        for (pattern,label) in patterns {
            guard let re = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive),
                  let hit = re.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)),
                  let range = Range(hit.range(at:1),in:input) else { continue }
            let money = label == "Expense" || label == "Income"
            let raw = String(input[range])
            guard let amount = money ? BudgetMonth.limitCents(raw) : Int(raw),
                  amount > 0, amount <= (money ? 1_000_000_000 : 100_000) else {
                return .clarify("Check the amount and try again.")
            }
            var note = ""
            if hit.numberOfRanges > 2, let title = Range(hit.range(at:2),in:input) { note = String(input[title]) }
            return .record(label,amount,note)
        }
        if ["log expense","log income","i spent ","spent ","i earned ","record expense"].contains(where:text.hasPrefix) {
            return .clarify("Use a dollar amount and a description, like “I spent 12.50 on lunch.”")
        }
        return nil
    }
}
