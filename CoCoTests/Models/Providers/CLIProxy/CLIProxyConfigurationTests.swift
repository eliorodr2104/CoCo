import Foundation
import Testing
@testable import CoCo

struct CLIProxyConfigurationTests {

    @Test("A file saved before chats could use the server is read as it was, and leaves it to Claude")
    func earlierFile() throws {
        let saved = #"{"baseURLString":"http://127.0.0.1:8317","isEnabled":true,"keyOrigin":"http://127.0.0.1:8317","lastTestedAt":780000000}"#
        let read  = try JSONDecoder().decode(CLIProxyConfiguration.self, from: Data(saved.utf8))
        #expect(read == CLIProxyConfiguration(
            isEnabled    : true,
            baseURLString: "http://127.0.0.1:8317",
            keyOrigin    : "http://127.0.0.1:8317",
            lastTestedAt : Date(timeIntervalSinceReferenceDate: 780_000_000)
        ))
        #expect(read.hasUsableKey && read.isInUse)
        #expect(read.usedRunner == .claude)
        #expect(read.offeredModels.map(\.title) == ["Provider default"])
    }

    @Test("The address each profile starts from is one CoCo agrees to, whichever way it is written")
    func suggestedAddresses() throws {
        for kind in APIProfileKind.allCases where kind != .custom {
            #expect(try CLIProxyEndpoint(kind.suggestedBaseURL).baseURL.absoluteString == kind.suggestedBaseURL)
        }
        #expect(try CLIProxyEndpoint("https://openrouter.ai/api/v1/").baseURL.absoluteString == APIProfileKind.openRouter.suggestedBaseURL)
    }

    @Test("Every profile is a provider, a file and a set of keys of its own; the first are those of earlier versions")
    func kinds() {
        let kinds = APIProfileKind.allCases
        #expect(kinds.map { APIProfileKind(provider: $0.provider) } == kinds)
        #expect(APIProfileKind(provider: .claudeCode) == nil)
        #expect(Set(kinds.map(\.fileName)).count == kinds.count && Set(kinds.map(\.keychainScope)).count == kinds.count)
        #expect(APIProfileKind.cliProxy.fileName == "cli-proxy.json" && APIProfileKind.cliProxy.keychainScope == "cliproxy")
    }
}
