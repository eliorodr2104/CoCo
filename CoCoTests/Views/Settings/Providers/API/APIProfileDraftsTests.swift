#if os(macOS)
import Testing
@testable import CoCo

@Suite("API profile drafts")
struct APIProfileDraftsTests {

    private func shown(
        _ kind       : APIProfileKind,
        address      : String = "",
        keyOrigin    : String? = nil,
        managementKey: String? = nil
    ) -> APIProfileDrafts.Shown {
        var configuration = CLIProxyConfiguration()
        configuration.baseURLString       = address
        configuration.keyOrigin           = keyOrigin
        configuration.managementKeyOrigin = managementKey
        return APIProfileDrafts.Shown(kind: kind, configuration: configuration)
    }

    @Test("Each server has its own from the first moment it is shown, and going to another and back loses nothing")
    func switching() {
        var drafts = APIProfileDrafts()
        let (ollama, router) = (shown(.ollama), shown(.openRouter, address: "https://openrouter.ai/api"))

        drafts[ollama].address = "http://mini.local"
        drafts[key: .ollama]   = APIProfileKeyEntry(text: "secret", isReplacing: true)
        drafts.settle(from: ollama, to: router)

        #expect(drafts[router].address == "https://openrouter.ai/api")
        #expect(!drafts[router].isChanged(from: router.configuration))
        #expect(drafts[key: .openRouter] == APIProfileKeyEntry())

        drafts.settle(from: router, to: ollama)
        #expect(drafts[ollama].address == "http://mini.local")
        #expect(drafts[key: .ollama].text == "secret")
    }

    @Test("What is typed goes with the server it was typed for, once that has another address")
    func settling() {
        var drafts = APIProfileDrafts()
        let (old, new) = (shown(.cliProxy, address: "http://one"), shown(.cliProxy, address: "http://two"))
        drafts[old].address    = "http://two/"
        drafts[key: .cliProxy] = APIProfileKeyEntry(text: "a")
        drafts[key: .ollama]   = APIProfileKeyEntry(text: "b")
        drafts.managementKey   = APIProfileKeyEntry(text: "c")

        drafts.settle(from: old, to: new)
        #expect(drafts[new].address == "http://two")
        #expect(drafts[key: .cliProxy].text.isEmpty)
        #expect(drafts.managementKey.text.isEmpty)
        #expect(drafts[key: .ollama].text == "b")
    }

    @Test("A key that is saved settles that key, and not the other one")
    func keys() {
        var drafts = APIProfileDrafts()
        drafts[key: .cliProxy] = APIProfileKeyEntry(text: "a")
        drafts.managementKey   = APIProfileKeyEntry(text: "c")

        let (bare, keyed) = (shown(.cliProxy), shown(.cliProxy, keyOrigin: "http://one:80"))
        drafts.settle(from: bare, to: keyed)
        #expect(drafts[key: .cliProxy].text.isEmpty)
        #expect(drafts.managementKey.text == "c")

        drafts.settle(from: keyed, to: shown(.cliProxy, keyOrigin: "http://one:80", managementKey: "http://one:80"))
        #expect(drafts.managementKey.text.isEmpty)
    }

    @Test("Typed back to what is saved, it follows what is saved again")
    func unchanged() {
        var drafts = APIProfileDrafts()
        let old = shown(.ollama)
        drafts[old].address = "http://other"
        drafts[old].address = APIProfileKind.ollama.suggestedBaseURL
        #expect(drafts == APIProfileDrafts())
    }
}
#endif
