import Foundation

// The release staging script and the iPhone parser must agree on destinations.
// No real hostname, user activity, external service or account is involved.
@main enum AssociationRoundTrip {
    struct Document:Decodable {
        struct Links:Decodable {
            struct Detail:Decodable {
                let appIDs:[String]
                let components:[[String:String]]
            }
            let details:[Detail]
        }
        let applinks:Links
    }
    static func main() throws {
        let site = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let data = try Data(contentsOf:site.appendingPathComponent(".well-known/apple-app-site-association"))
        let entries = try JSONDecoder().decode(Document.self,from:data).applinks.details
        guard entries.count == 1,entries[0].appIDs == ["ABC1234567.com.compasslifezero.rebuilt"] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let host = "links.example.org"
        var seen = Set<String>()
        for component in entries[0].components {
            guard component.count == 1, let path = component["/"], seen.insert(path).inserted,
                  let expected = UniversalLink.paths[path],
                  let route = UniversalLink(webpage:URL(string:"https://"+host+path),host:host),
                  route.destination == expected,path == "/open/" + expected.title.lowercased(),
                  UniversalLink(webpage:URL(string:"https://"+host+path+"?execute=true"),host:host) == nil,
                  UniversalLink(webpage:URL(string:"https://"+host+path),host:"other.example.org") == nil
            else { throw CocoaError(.fileReadCorruptFile) }
            let fallback = try String(contentsOf:site.appendingPathComponent(String(path.dropFirst())),encoding:.utf8)
            guard fallback.contains("Open "+expected.title+" in Compass") else {
                throw CocoaError(.fileReadCorruptFile)
            }
            print("PASS •",path,"→",expected.title,"• query and other host rejected")
        }
        guard seen == Set(UniversalLink.paths.keys) else { throw CocoaError(.fileReadCorruptFile) }
    }
}
