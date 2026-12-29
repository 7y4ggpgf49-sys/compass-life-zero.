import Foundation

@main enum CloudSessionTest {
    static func main() throws {
        let now = Date(), account = UUID()
        let fixture = CloudSession(origin:"https://example.org",account:account,email:"",access:"access",refresh:"refresh",expiry:now.addingTimeInterval(120))
        let record = try JSONDecoder().decode(CloudSession.self,from:JSONEncoder().encode(fixture))
        precondition(record.valid(for:fixture.origin,account:account))
        precondition(!record.valid(for:"https://other.example"))
        precondition(!record.valid(for:fixture.origin,account:UUID()))
        precondition(!record.needsRefresh(at:now))
        precondition(record.needsRefresh(at:now.addingTimeInterval(31)))
        precondition(CloudSession.revoked(400,code:"refresh_token_not_found"))
        precondition(CloudSession.revoked(401,code:nil))
        for status in [400,429,503] { precondition(!CloudSession.revoked(status,code:nil)) }
        print("PASS • device session identity, expiry and transient failures")
    }
}
