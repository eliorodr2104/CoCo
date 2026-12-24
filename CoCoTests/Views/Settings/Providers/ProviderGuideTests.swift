#if os(macOS)
import Testing
@testable import CoCo

@Suite("Provider guide")
struct ProviderGuideTests {

    private func guide(
        _ status    : ProviderDiscoveryResult.Status,
        bridge      : ACPAgentProfile.BridgeKind? = .acp,
        login       : ProviderDiscoveryResult.LoginStatus = .unknown,
        hint        : String? = "agent login",
        hasAdapter  : Bool = false,
        isInstalled : Bool = false
    ) -> ProviderGuide {
        let result = ProviderDiscoveryResult(
            provider    : .claudeCode,
            bridge      : bridge,
            displayName : "Claude",
            executable  : "claude",
            resolvedPath: nil,
            status      : status,
            loginStatus : login,
            loginHint   : hint
        )
        return ProviderGuide(
            result            : result,
            availability      : ProviderAvailability(result: result),
            hasAdapter        : hasAdapter,
            isAdapterInstalled: isInstalled
        )
    }

    @Test("One that works has nothing left to do")
    func ready() {
        #expect(guide(.ready).action == nil)
        #expect(guide(.ready, hasAdapter: true, isInstalled: true).action == nil)
        #expect(guide(.ready).state == "Ready")
    }

    @Test("One that works through its CLI is offered its adapter, which is installed only when it is not there")
    func upgrade() {
        #expect(guide(.ready, bridge: .claudeCLI, hasAdapter: true).action == .installAdapter)
        #expect(guide(.ready, bridge: .claudeCLI, hasAdapter: true, isInstalled: true).action == .useAdapter)
        #expect(guide(.ready, bridge: .claudeCLI, hasAdapter: true).state == "Ready")
    }

    @Test("One that is not there is looked for again, and nothing is promised to install it")
    func missing() {
        #expect(guide(.missing).action == .scanAgain)
        #expect(guide(.missing, bridge: .claudeCLI, hasAdapter: true).action == .scanAgain)
        #expect(guide(.missing, bridge: .claudeCLI, hasAdapter: true, isInstalled: true).action == .useAdapter)
        // Here what is missing is the adapter itself.
        #expect(guide(.missing, hasAdapter: true).action == .installAdapter)
        #expect(guide(.inaccessible).action == .scanAgain)
    }

    @Test("Signing in gives the command for it, when it is known")
    func signIn() {
        #expect(guide(.ready, login: .required).action == .copySignIn(command: "agent login"))
        #expect(guide(.ready, login: .required, hint: nil).action == .scanAgain)
    }

    @Test("One with no way to start it is set up elsewhere")
    func setUp() {
        #expect(guide(.unsupported, bridge: nil).action == .setUp)
    }
}
#endif
