#if os(macOS)
import Testing
@testable import CoCo

@Suite("Provider adapter state")
struct ProviderAdapterStateTests {

    private func state(
        bridge    : ProviderProfile.BridgeKind,
        path      : String? = nil,
        adapterAt : String? = nil
    ) -> ProviderAdapterState {
        let result = ProviderDiscoveryResult(
            provider    : .claudeCode,
            bridge      : bridge,
            displayName : "Claude Code",
            executable  : "claude",
            resolvedPath: path,
            status      : path == nil ? .missing : .ready
        )
        return ProviderAdapterState(ProviderAgent(result: result, adapterPath: adapterAt))
    }

    @Test("It is in use only when the agent is started through it, and missing only when that cannot be")
    func states() {
        #expect(state(bridge: .claudeCLI, path: "/bin/claude") == .notInstalled)
        #expect(state(bridge: .claudeCLI, path: "/bin/claude", adapterAt: "/bin/adapter") == .installed)
        #expect(state(bridge: .acp, path: "/bin/adapter", adapterAt: "/bin/adapter") == .inUse)
        #expect(state(bridge: .acp) == .missing)
        // Another path was put in its place.
        #expect(state(bridge: .acp, path: "/opt/mine") == .inUse)
    }

    @Test("Each tells what it is for on one line")
    func words() {
        for state in ProviderAdapterState.allCases {
            #expect(state.role.count <= 42, "\(state.role)")
            #expect(!state.role.contains("\u{2014}"))
        }
        #expect(Set(ProviderAdapterState.allCases.map(\.title)).count == ProviderAdapterState.allCases.count)
    }
}
#endif
