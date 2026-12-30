import Foundation

enum AccessProbe:String,CaseIterable,Identifiable {
    case server = "Private server", ai = "AI model catalog", generation = "AI response", backup = "Free backup response", gmail = "Gmail", calendar = "Google Calendar", bank = "Bank link", credit = "Credit service"
    var id:String { rawValue }

    enum Outcome:Equatable {
        case verified(String), unverified(String), failure(String)
        var failed:Bool { if case .failure = self { return true }; return false }
        var description:String {
            switch self {
            case let .verified(text):return "Verified · " + text
            case let .unverified(text):return text
            case let .failure(text):return "Check failed · " + text
            }
        }
    }
    static func response(_ answer:String) -> Outcome {
        guard answer.trimmingCharacters(in:.whitespacesAndNewlines) == "COMPASS_READY" else { return .failure("Unexpected test response") }
        return .verified("Received expected test reply")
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

extension AccessProbe {
    var code:String {
        switch self {
        case .server:return "server"
        case .ai:return "groq"
        case .generation:return "generation"
        case .backup:return "backup"
        case .gmail:return "gmail"
        case .calendar:return "calendar"
        case .credit:return "credit"
        case .bank:return "bank"
        }
    }
    static func explain(_ code:Int,provider:Int?) -> Outcome {
        switch provider {
        case 400?,401?:return .failure("Provider rejected authorization. Check credentials or renew an expired grant.")
        case 403?:return .failure("Provider denied access. Check API enablement, permissions and scopes.")
        case 429?:return .failure("Provider rate limit. Retry later.")
        default:break
        }
        switch code {
        case 404,405:return .failure("Endpoint unavailable. Check the private server deployment and base URL.")
        case 502:return .failure("Upstream response failed. Check provider configuration and availability.")
        case 504,-1001:return .failure("Request timed out. Retry on a stable connection.")
        case -1009,-1005,-1004,-1003:return .failure("Network unavailable or disconnected.")
        default:return error(code)
        }
    }
    func guidance(_ value:String?) -> String {
        switch value {
        case "disabled":return "Disabled on server. Review the service enable flag."
        case "credentials":return "Misconfigured. The server is missing required credentials or a calendar ID."
        case "consent":return "Google authorization missing. Connect and approve read access."
        case "redirect":return "Check public HTTPS backend origin and callback setup."
        case "sandbox":return "Sandbox only. Production eligibility required."
        case "liveOff":return "Live bank access disabled."
        default:return ""
        }
    }
}
