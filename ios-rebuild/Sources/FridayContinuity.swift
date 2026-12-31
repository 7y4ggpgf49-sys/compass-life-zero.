import Foundation

/// The transcript remains in DailyRecord. This encrypted index contains only
/// byte lengths and eligibility, never an extra copy of the conversation.
struct FridayContinuity:Codable {
    struct Turn:Equatable {
        var role:String
        var text:String
        var local:Bool
    }
    struct Span:Codable {
        var role:String
        var count:Int
        var local:Bool
    }
    var key:String
    var fingerprint:Data
    var spans:[Span]
    // An explicit history exclusion survives relaunch even if the old encrypted
    // index is recovered from its repair mirror. Missing epochs are legacy v1.
    var historyEpoch:String?
    init(key:String,fingerprint:Data,turns:[Turn],historyEpoch:String? = nil) {
        self.historyEpoch = historyEpoch
        self.key = key
        self.fingerprint = fingerprint
        spans = turns.map { Span(role:$0.role,count:$0.text.utf8.count,local:$0.local) }
    }
    func restore(key:String,fingerprint:Data,text:String,allowContext:Bool,historyEpoch:String? = nil) -> [Turn]? {
        // Each turn needs at least the UTF-8 prefix, even an empty one. Reject
        // impossible metadata without demoting a long genuine chat to one line.
        guard self.key == key,self.fingerprint == fingerprint,!spans.isEmpty,
              spans.count <= text.utf8.count / "user · ".utf8.count else { return nil }
        let permitted = allowContext && self.historyEpoch == historyEpoch
        var bytes = text.utf8[...]
        var result = [Turn]()
        for span in spans {
            guard ["assistant","user"].contains(span.role),span.count >= 0 else { return nil }
            let prefix = ((result.isEmpty ? "" : "\n\n")+span.role+" · ").utf8
            guard bytes.starts(with:prefix) else { return nil }
            bytes = bytes.dropFirst(prefix.count)
            let part = bytes.prefix(span.count)
            guard part.count == span.count,let value = String(bytes:part,encoding:.utf8) else { return nil }
            result.append(Turn(role:span.role,text:value,local:span.local || !permitted))
            bytes = bytes.dropFirst(span.count)
        }
        return bytes.isEmpty ? result : nil
    }
}
