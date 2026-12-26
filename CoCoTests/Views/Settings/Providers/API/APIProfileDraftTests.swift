#if os(macOS)
import Testing
@testable import CoCo

@Suite("API profile draft")
struct APIProfileDraftTests {

    private func configuration(_ address: String, isEnabled: Bool = true) -> CLIProxyConfiguration {
        var configuration = CLIProxyConfiguration()
        configuration.baseURLString = address
        configuration.isEnabled     = isEnabled
        return configuration
    }

    @Test("Each preset offers its usual address, which is not in use until it is saved", arguments: [
        (APIProfileKind.cliProxy, "http://localhost:8317"),
        (.ollama, "http://localhost:11434"),
        (.openRouter, "https://openrouter.ai/api"),
        (.custom, ""),
    ])
    func presets(kind: APIProfileKind, address: String) {
        let empty = CLIProxyConfiguration()
        let draft = APIProfileDraft(of: kind, configuration: empty)
        #expect(draft.address == address)
        #expect(draft.problem == nil)
        #expect(draft.canBeSaved(over: empty) == !address.isEmpty)
        #expect(!draft.allowsKey(for: empty))
        #expect(!draft.allowsTest(of: empty, isBusy: false))
    }

    @Test("What is saved comes before the preset")
    func saved() {
        let saved = configuration("https://example.com")
        let draft = APIProfileDraft(of: .ollama, configuration: saved)
        #expect(draft.address == "https://example.com")
        #expect(!draft.isChanged(from: saved))
        #expect(!draft.canBeSaved(over: saved))
        #expect(draft.allowsKey(for: saved))
        #expect(draft.allowsTest(of: saved, isBusy: false))
        #expect(!draft.allowsTest(of: saved, isBusy: true))
        #expect(!draft.allowsTest(of: configuration("https://example.com", isEnabled: false), isBusy: false))
    }

    @Test("An address that cannot be used is not saved, and says why", arguments: [
        ("localhost:8317", CLIProxyEndpoint.Problem.invalid),
        ("ftp://example.com", .schemeUnsupported),
        ("http://example.com", .insecureRemote),
        ("https://me:secret@example.com", .credentialsInURL),
        ("https://example.com?key=1", .extraParts),
    ])
    func problems(address: String, problem: CLIProxyEndpoint.Problem) {
        var draft = APIProfileDraft()
        draft.address = address
        #expect(draft.problem == problem)
        #expect(!draft.canBeSaved(over: CLIProxyConfiguration()))
    }

    @Test("While the address is being changed no key is taken and nothing is asked: both are for the saved one")
    func changing() {
        let saved = configuration("https://example.com")
        var draft = APIProfileDraft(of: .custom, configuration: saved)
        draft.address = " https://other.example.com "
        #expect(draft.canBeSaved(over: saved))
        #expect(!draft.allowsKey(for: saved))
        #expect(!draft.allowsTest(of: saved, isBusy: false))

        // Emptied, the server is taken away.
        draft.address = "  "
        #expect(draft.problem == nil)
        #expect(draft.canBeSaved(over: saved))
    }
}
#endif
