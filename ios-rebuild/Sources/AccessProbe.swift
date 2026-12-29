import Foundation

enum AccessProbe:String,CaseIterable,Identifiable {
    case server = "Private server", ai = "AI model catalog", gmail = "Gmail", calendar = "Google Calendar", bank = "Bank link", credit = "Credit service"
    var id:String { rawValue }

    enum Outcome:Equatable {
        case verified(String), unverified(String), failure(String)
        var description:String {
            switch self {
            case let .verified(text):return "Verified · " + text
            case let .unverified(text):return text
            case let .failure(text):return "Check failed · " + text
            }
        }
    }
    static func authorization(_ allowed:Bool) -> Outcome {
        allowed ? .verified("Google read access") : .failure("Reconnect Google")
    }
    static func bankResult(mode:String,links:Int,accounts:Int?) -> Outcome {
        guard links > 0 else { return .unverified("No linked institution") }
        guard mode == "production" else { return .unverified("Test environment only") }
        guard let accounts else { return .unverified("Link saved · live check off") }
        return accounts > 0 ? .verified("Plaid returned linked accounts") : .failure("No accounts returned")
    }
    static func error(_ code:Int) -> Outcome {
        switch code {
        case 401,403:return .failure("Access denied. Check sign-in and permissions.")
        case 429:return .failure("Rate limited. Try later.")
        case 503:return .failure("Service unavailable or disabled")
        default:return .failure("No confirmed response. Check the connection.")
        }
    }
}
