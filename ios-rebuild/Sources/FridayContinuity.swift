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
    init(key:String,fingerprint:Data,turns:[Turn]) {
        self.key = key
        self.fingerprint = fingerprint
        spans = turns.map { Span(role:$0.role,count:$0.text.utf8.count,local:$0.local) }
    }
    func restore(key:String,fingerprint:Data,text:String,allowContext:Bool) -> [Turn]? {
        guard self.key == key,self.fingerprint == fingerprint,!spans.isEmpty,spans.count <= 2048 else { return nil }
        var bytes = text.utf8[...]
        var result = [Turn]()
        for span in spans {
            guard ["assistant","user"].contains(span.role),span.count >= 0 else { return nil }
            let prefix = ((result.isEmpty ? "" : "\n\n")+span.role+" · ").utf8
            guard bytes.starts(with:prefix) else { return nil }
            bytes = bytes.dropFirst(prefix.count)
            let part = bytes.prefix(span.count)
            guard part.count == span.count,let value = String(bytes:part,encoding:.utf8) else { return nil }
            result.append(Turn(role:span.role,text:value,local:span.local || !allowContext))
            bytes = bytes.dropFirst(span.count)
        }
        return bytes.isEmpty ? result : nil
    }
}
