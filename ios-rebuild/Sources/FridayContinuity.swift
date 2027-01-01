import Foundation

/// The transcript remains in DailyRecord. This encrypted index contains only
/// byte lengths, digests and eligibility, never a copy of the conversation.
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
    // Identifies the saved bytes independently of the provider-bound digest.
    // This is inside DeviceEnvelope, never in preferences or model context.
    // Older indices have no second digest and require the original binding.
    var transcriptDigest:Data?
    // An explicit history exclusion survives relaunch even if the old encrypted
    // index is recovered from its repair mirror. Missing epochs are legacy v1.
    var historyEpoch:String?
    init(key:String,fingerprint:Data,turns:[Turn],historyEpoch:String? = nil,transcriptDigest:Data? = nil) {
        self.transcriptDigest = transcriptDigest
        self.historyEpoch = historyEpoch
        self.key = key
        self.fingerprint = fingerprint
        spans = turns.map { Span(role:$0.role,count:$0.text.utf8.count,local:$0.local) }
    }
    func restore(key:String,fingerprint:Data,text:String,allowContext:Bool,historyEpoch:String? = nil,transcriptDigest:Data? = nil) -> [Turn]? {
        // Each turn needs at least the UTF-8 prefix, even an empty one. Reject
        // impossible metadata without demoting a long genuine chat to one line.
        let sameProvider = !fingerprint.isEmpty && self.fingerprint == fingerprint
        if let expected = self.transcriptDigest {
            guard !expected.isEmpty,expected == transcriptDigest else { return nil }
        } else if !sameProvider { return nil }
        guard self.key == key,!spans.isEmpty,
              spans.count <= text.utf8.count / "user · ".utf8.count else { return nil }
        let permitted = sameProvider && allowContext && self.historyEpoch == historyEpoch
        var bytes = text.utf8[...]
        var remaining = bytes.count
        var result = [Turn]()
        result.reserveCapacity(spans.count)
        for span in spans {
            guard ["assistant","user"].contains(span.role),span.count >= 0 else { return nil }
            let prefix = ((result.isEmpty ? "" : "\n\n")+span.role+" · ").utf8
            guard bytes.starts(with:prefix),span.count <= remaining - prefix.count else { return nil }
            remaining -= prefix.count + span.count
            bytes = bytes.dropFirst(prefix.count)
            let part = bytes.prefix(span.count)
            guard part.count == span.count,let value = String(bytes:part,encoding:.utf8) else { return nil }
            result.append(Turn(role:span.role,text:value,local:span.local || !permitted))
            bytes = bytes.dropFirst(span.count)
        }
        return bytes.isEmpty ? result : nil
    }
}

extension FridayContinuity {
    static func transcript(_ turns:[Turn]) -> String {
        // Append directly instead of building a second array of prefixed copies.
        var result = ""
        for turn in turns {
            if !result.isEmpty { result += "\n\n" }
            result += turn.role
            result += " · "
            result += turn.text
        }
        return result
    }

    static func reconcileDraft(saved:String?,current:String) -> String? {
        guard let saved,!saved.isEmpty else { return current }
        guard current.isEmpty || current.utf8.elementsEqual(saved.utf8) else { return nil }
        return saved
    }

    enum InputSource:Equatable { case mainDraft, compactDraft, independent }

    /// A control command or a late async response must never erase unrelated
    /// input. Exact bytes preserve distinctions hidden by Unicode equivalence.
    static func consumesDraft(source:InputSource,field:InputSource,current:String,submitted:String,
                              accepted:Bool) -> Bool {
        accepted && source != .independent && source == field && !submitted.isEmpty &&
            current.utf8.elementsEqual(submitted.utf8)
    }

    /// Detach a removed archive only at its last confirmed boundary. If the
    /// boundary cannot be found, never reconstruct an old transcript.
    static func afterRemoval(ids:[UUID],savedTail:UUID?,userAt:(Int)->Bool) -> Int {
        guard let savedTail,let i = ids.lastIndex(of:savedTail) else { return ids.count }
        // Never archive an orphaned response to a removed question.
        return ids.indices.dropFirst(i+1).first(where:userAt) ?? ids.count
    }
}
