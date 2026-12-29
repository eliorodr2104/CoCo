#if os(macOS)
import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import CoCo

/// Agents that are made up and a registry that saves nothing: none of this Mac's is started.
@MainActor
@Suite("Provider list model")
struct ProviderListModelTests {

    private let profiles: [ModelProvider: ProviderProfile] = [
        .claudeCode: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/sh"),
        .openCode  : ProviderProfile(provider: .openCode, executable: "/bin/coco-not-there"),
    ]

    private func model(
        settling: Duration = .zero,
        agent   : @escaping @Sendable () -> StubAgent = { StubAgent(.claudeCode) }
    ) -> (ProviderListModel, ProviderRegistry) {
        let registry = ProviderRegistry(profiles: profiles, clientFactory: { _, _, _ in agent() })
        let updates  = ACPAdapterUpdateChecker { _ in throw URLError(.notConnectedToInternet) }
        return (ProviderListModel(registry: registry, diagnostics: ProviderDiagnosticsStore(), settling: settling, updates: updates), registry)
    }

    @Test("The list is loading until it is read, then keeps what it shows while it is read again")
    func refresh() async {
        let (model, _) = model()
        #expect(model.list.phase == .loading)
        #expect(model.badge(of: .claudeCode) == nil)

        await model.refresh()
        #expect(model.list.phase == .ready)
        #expect(model.badge(of: .claudeCode) == .ready)
        #expect(model.badge(of: .openCode) == .notFound)
        #expect(model.badge(of: .anthropic) == .notSetUp)
        #expect(Set(model.list.agents.keys).isSuperset(of: ProviderAgent.order))

        let again = Task { await model.refresh() }
        await Task.yield()
        #expect(model.list.phase == .refreshing)
        #expect(model.badge(of: .claudeCode) == .ready)
        await again.value
        #expect(model.list.phase == .ready)
    }

    @Test("Only the first facts wait for the pane to arrive")
    func settling() async {
        let (model, _) = model(settling: .milliseconds(120))
        let clock = ContinuousClock()
        #expect(await clock.measure { await model.refresh() } >= .milliseconds(120))
        #expect(model.list.phase == .ready)
    }

    @Test("Opened again, the pane starts from what it showed; with other services it does not")
    func reopened() async {
        let (first, registry) = model()
        await first.refresh()
        #expect(ProviderListModel(registry: registry, diagnostics: ProviderDiagnosticsStore()).list == first.list)
        #expect(model().0.list.phase == .loading)
    }

    @Test("One that is off says so and is of no count, and is what it was once it is on")
    func enablement() async {
        let (model, _) = model()
        #expect(model.badge(of: .claudeCode, disabled: [.claudeCode]) == .disabled)
        await model.refresh()
        let all = model.tally(disabled: [])
        #expect(all == ProviderTally(ProviderAgent.order.compactMap(model.badge)))
        #expect(all.ready == 1)
        #expect(model.badge(of: .claudeCode, disabled: [.claudeCode]) == .disabled)
        #expect(model.badge(of: .openCode, disabled: [.claudeCode]) == .notFound)
        #expect(model.tally(disabled: [.claudeCode]).ready == 0)
        #expect(model.tally(disabled: [.claudeCode]).notFound == all.notFound)
        #expect(model.badge(of: .claudeCode, disabled: []) == .ready)
    }

    @Test("The card is as tall while it loads as it is once it is read")
    func height() async {
        let (model, _) = model()
        let host = NSHostingView(
            rootView: ProviderAgentsSection(model: model, onSetUp: {}, openProvider: .constant(nil)).frame(width: 600)
        )
        let loading = host.fittingSize
        #expect(loading.height > CGFloat(ProviderAgent.order.count) * ProviderAgentHeader.height)
        await model.refresh()
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize == loading)
    }

    @Test("A test tells who is signed in, and a signed out agent is started anew for the next one")
    func signIn() async {
        let starts = Mutex(0)
        let (model, _) = model {
            let isFirst = starts.withLock { count in
                count += 1
                return count == 1
            }
            return StubAgent(.claudeCode, failure: isFirst ? .signInRequired(.claudeCode) : nil)
        }
        await model.refresh()
        await model.test(.claudeCode)
        #expect(model.tests[.claudeCode] == .signInRequired)
        #expect(model.badge(of: .claudeCode) == .signInRequired)
        #expect(model.testedAt[.claudeCode] != nil)

        await model.test(.claudeCode)
        #expect(model.tests[.claudeCode] == .connected)
        #expect(model.badge(of: .claudeCode) == .connected)
        #expect(starts.withLock { $0 } == 2)
    }

    @Test("What went wrong in a test is kept, and forgotten once the agent is started another way")
    func change() async {
        let (model, registry) = model { StubAgent(.claudeCode, failure: .rpcError(code: ProviderError.toolFailure, message: "Broken")) }
        await model.refresh()
        await model.test(.claudeCode)
        #expect(model.tests[.claudeCode] == .failed(message: "Broken"))

        await model.save(ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/zsh"))
        #expect(model.tests[.claudeCode] == nil)
        #expect(await registry.profile(for: .claudeCode)?.executable == "/bin/zsh")
        #expect(model.list.agents[.claudeCode]?.place == "/bin/zsh")
        #expect(model.list.agents[.claudeCode]?.isCustomized == true)

        await model.save(ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "  "))
        #expect(model.problems[.claudeCode] == "Executable path cannot be empty.")
        #expect(await registry.profile(for: .claudeCode)?.executable == "/bin/zsh")
    }
}
#endif
