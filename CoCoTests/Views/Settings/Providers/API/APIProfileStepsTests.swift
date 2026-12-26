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
}
#endif
