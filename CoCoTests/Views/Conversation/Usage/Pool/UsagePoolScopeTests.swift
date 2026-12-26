#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The limits of the accounts behind CLIProxyAPI belong to its chats. Every other agent keeps the person's own plan.
@MainActor
@Suite("Whose limits a chat shows")
struct UsagePoolScopeTests {

    @Test("Only a chat of CLIProxyAPI has its accounts", arguments: ModelProvider.allCases)
    func scope(provider: ModelProvider) {
        let services = AppServices.isolated()
        #expect((services.pool(for: provider) != nil) == (provider == .cliProxy))
        #expect(services.pool(for: .cliProxy)?.kind == .cliProxy)
    }

    @Test("The plan of Codex and Claude is theirs, whatever the server is set to")
    func plans() async throws {
        let services = AppServices.isolated()
        let proxy    = try #require(services.pool(for: .cliProxy))
        try proxy.setBaseURL("https://example.com")
        proxy.setEnabled(true)
        proxy.setConnectsDirectly(true)
        let own = try #require(DebugSamples.codexLimits())
        for provider in [ModelProvider.codex, .claudeCode] {
            services.noteLimits(own, of: provider)
            #expect(services.planLimits[provider]?.windows == own.windows)
            #expect(services.pool(for: provider) == nil)
        }
        #expect(services.planLimits[.cliProxy] == nil)
    }

    @Test("The popover grows by the accounts only where they are given")
    func popover() {
        func height(_ provider: ModelProvider, pool: CLIProxyStore?) -> CGFloat {
            NSHostingView(rootView: UsagePopover(
                provider  : provider,
                model     : "GPT-5",
                usage     : nil,
                context   : .waiting,
                limits    : nil,
                pool      : pool,
                loadWeek  : { nil },
                onSettings: {}
            )).fittingSize.height
        }
        let services = AppServices.isolated()
        let plain    = height(.codex, pool: services.pool(for: .codex))
        #expect(plain == height(.cliProxy, pool: nil))
        #expect(height(.cliProxy, pool: services.pool(for: .cliProxy)) > plain)
    }
}
#endif
