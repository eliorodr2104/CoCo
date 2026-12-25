import Foundation
import Testing
@testable import CoCo

@Suite("What a bundle says of updates")
struct UpdateConfigurationTests {

    private static let feed = "https://example.com/appcast.xml"
    private static let key  = Data(repeating: 7, count: 32).base64EncodedString()

    @Test("A key that is a key, and a feed")
    func complete() {
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": Self.key, "SUFeedURL": Self.feed]) != nil)
        #expect(UpdateConfiguration(info: ["SUPublicEDKey": Self.key]) == nil)
    }

    @Test("No key, an empty one, a setting that was not replaced or something else is no key", arguments: [
        nil, "", "  ", "$(SPARKLE_PUBLIC_ED_KEY)", "your-key-here", Data(repeating: 7, count: 31).base64EncodedString(),
    ])
    func incomplete(key: String?) {
        var info: [String: Any] = ["SUFeedURL": Self.feed]
        info["SUPublicEDKey"] = key
        #expect(UpdateConfiguration(info: info) == nil)
    }

    @Test("The app's own bundle has the feed, and no key that is not a real one")
    func bundle() {
        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["SUFeedURL"] as? String == "https://github.com/eliorodr2104/CoCo/releases/latest/download/appcast.xml")
        #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        let key = info["SUPublicEDKey"] as? String ?? ""
        #expect(key.isEmpty || UpdateConfiguration(info: info) != nil)
    }
}
