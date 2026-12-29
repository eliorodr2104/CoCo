#if os(macOS)
import Testing
@testable import CoCo

@Suite("API profile steps")
struct APIProfileStepsTests {

    private func steps(
        _ kind   : APIProfileKind,
        address  : String = "https://example.com",
        isEnabled: Bool = true,
        keyOrigin: String? = nil,
        state    : CLIProxyConnectionState? = nil
    ) -> [ProviderStep.State] {
        var configuration = CLIProxyConfiguration()
        configuration.baseURLString = address
        configuration.isEnabled     = isEnabled
        configuration.keyOrigin     = keyOrigin
        let steps = APIProfileSteps(kind: kind, configuration: configuration, state: state ?? configuration.restingState)
        return [steps.server, steps.key, steps.connection]
    }

    @Test("The address comes first, then a key where one is needed, then the test")
    func order() {
        #expect(steps(.openRouter, address: "") == [.current, .upcoming, .upcoming])
        #expect(steps(.openRouter) == [.done, .current, .upcoming])
        #expect(steps(.openRouter, keyOrigin: "https://example.com:443") == [.done, .done, .current])
        #expect(steps(.ollama) == [.done, .upcoming, .current])
        #expect(steps(.ollama, isEnabled: false) == [.done, .upcoming, .upcoming])
    }

    @Test("A key of another server stops the test")
    func mismatch() {
        #expect(steps(.ollama, keyOrigin: "https://other.example.com:443") == [.done, .attention, .upcoming])
    }

    @Test("The last step tells what came of the test")
    func tested() {
        #expect(steps(.ollama, state: .connected(models: [])).last == .done)
        #expect(steps(.ollama, state: .failed(message: "no")).last == .failed)
    }

    @Test("Chats do without a management key, so it is never what comes next; one that was refused is told")
    func management() {
        func step(_ origin: String?, _ limits: CLIProxyLimitsLoadState = .idle) -> ProviderStep.State {
            var configuration = CLIProxyConfiguration()
            configuration.baseURLString       = "https://example.com"
            configuration.isEnabled           = true
            configuration.managementKeyOrigin = origin
            return APIProfileSteps(kind: .cliProxy, configuration: configuration, state: .notTested, limits: limits).management
        }
        #expect(step(nil) == .upcoming)
        #expect(step("https://example.com:443") == .done)
        #expect(step("https://other.example.com:443") == .attention)
        #expect(step("https://example.com:443", .failed(message: "no", isAuthError: true, previous: nil)) == .failed)
        #expect(step("https://example.com:443", .failed(message: "no", isAuthError: false, previous: nil)) == .done)
    }

    @Test("What only some servers have follows the server alone, whichever was shown before")
    func parts() {
        func parts(_ kind: APIProfileKind, address: String = "https://example.com", keyOrigin: String? = nil) -> [Bool] {
            var configuration = CLIProxyConfiguration()
            configuration.baseURLString = address
            configuration.keyOrigin     = keyOrigin
            let steps = APIProfileSteps(kind: kind, configuration: configuration, state: configuration.restingState)
            return [steps.hasRunner, steps.hasManagement, steps.hasAccounts, steps.earlierServer != nil]
        }
        // Runs through, management key, accounts, a key of another server.
        for _ in 0 ..< 2 {
            #expect(parts(.ollama) == [true, false, false, false])
            #expect(parts(.cliProxy) == [false, true, true, false])
            #expect(parts(.cliProxy, address: "") == [false, true, false, false])
            #expect(parts(.openRouter, keyOrigin: "https://other.example.com:443") == [true, false, false, true])
            #expect(parts(.custom, address: "") == [true, false, false, false])
        }
    }
}
#endif
