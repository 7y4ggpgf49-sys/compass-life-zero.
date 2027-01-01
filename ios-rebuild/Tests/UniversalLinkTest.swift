import Foundation

@main enum UniversalLinkTest {
    static func main() {
        let host = "links.example.org"
        let origin = "https://" + host
        let expected = ["today","planner","friday","search","settings","life","missions","profile","inbox"]
        precondition(UniversalLink.paths.count == expected.count)
        for (code,name) in expected.enumerated() {
            let page = URL(string:origin + "/open/" + name)
            let parsed = UniversalLink(webpage:page,host:host)
            precondition(parsed?.destination.rawValue == code)
            precondition(parsed?.id != UniversalLink(webpage:page,host:host)?.id)
        }
        let invalid = ["http://links.example.org",origin + ".other.org",origin + "@bad.example",
                       "https://evil@links.example.org",origin + ":443",origin + ".",origin + "/a/..",
                       "https://child.links.example.org","https://links%2eexample.org"]
        for value in invalid {
            precondition(UniversalLink(webpage:URL(string:value + "/open/life"),host:host) == nil)
        }
        for path in ["/","/open/friday?command=send","/open/friday#approve","/open/%66riday","/open/Friday",
                     "/open/life/","/open/life/../missions","/open/life?","/open/life#","/open/profile/delete",
                     "//open/life","/open/life%2fsearch","/open/anything","/open/1"] {
            precondition(UniversalLink(webpage:URL(string:origin + path),host:host) == nil)
        }
        precondition(UniversalLink(webpage:nil,host:host) == nil)
        for domain in [nil,"","127.0.0.1","localhost","*.example.org","$(COMPASS_LINK_HOST)","a/b.example.org"] as [String?] {
            let url = URL(string:"https://" + (domain ?? host) + "/open/life")
            precondition(UniversalLink(webpage:url,host:domain) == nil)
        }
        print("PASS • exact HTTPS routes map to all nine Compass destinations. Invalid hosts and executable input rejected.")
    }
}
