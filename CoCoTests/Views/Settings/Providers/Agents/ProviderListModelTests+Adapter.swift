#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// Connecting through an ACP adapter. npm is neither run nor asked: what it would do is made up.
extension ProviderListModelTests {

    typealias InstallError = ACPAdapterInstaller.InstallError

    private nonisolated final class Npm: Sendable {
        private let asked = Mutex<[String]>([])
        private let gate  = Mutex(false)
        var commands: [String] { asked.withLock { $0 } }
        func finish() { gate.withLock { $0 = true } }

        /// Runs until `finish()`.
        func run(_ adapter: ACPAdapterRecommendation, _ version: ACPAdapterVersion?) async {
            asked.withLock { $0.append(adapter.installCommand(of: version)) }
            while !gate.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(2)) }
        }
    }

    private func adapterModel(
        latest : String? = nil,
        agent  : @escaping @Sendable () -> StubAgent = { StubAgent(.claudeCode) },
        install: @escaping ACPAdapterInstaller.Install = { _, _ throws(InstallError) in "/bin/adapter" }
    ) -> (ProviderListModel, ProviderRegistry) {
        let registry = ProviderRegistry(
            profiles     : [.claudeCode: ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/sh")],
            clientFactory: { _, _, _ in agent() }
        )
        let updates = ACPAdapterUpdateChecker { url in
            guard let latest else { throw URLError(.notConnectedToInternet) }

            let name = url.pathComponents.dropFirst().dropLast().joined(separator: "/")
            return Data(#"{"name":"\#(name)","version":"\#(latest)"}"#.utf8)
        }
        return (
            ProviderListModel(registry: registry, diagnostics: ProviderDiagnosticsStore(), settling: .zero, updates: updates, install: install),
            registry
        )
    }

    private func wait(until isTrue: () -> Bool) async {
        for _ in 0 ..< 500 where !isTrue() { try? await Task.sleep(for: .milliseconds(2)) }
    }

    @Test("Once npm is done the agent is started through its adapter and tested, with nothing more to press")
    func installs() async throws {
        let npm = Npm()
        let (model, registry) = adapterModel(install: { adapter, version throws(InstallError) in
            await npm.run(adapter, version)
            return "/bin/adapter"
        })
        await model.refresh()
        #expect(model.setup(of: .claudeCode) == .ready)

        let work = Task { await model.installAdapter(of: .claudeCode) }
        await wait { !npm.commands.isEmpty }
        #expect(model.setup(of: .claudeCode) == .installing)
        #expect(model.tests[.claudeCode] == nil)
        #expect(await registry.profile(for: .claudeCode)?.bridge == .claudeCLI)
        // Pressed again it is not run twice.
        await model.installAdapter(of: .claudeCode)

        npm.finish()
        await work.value
        #expect(npm.commands == ["npm install -g @agentclientprotocol/claude-agent-acp"])
        #expect(await registry.profile(for: .claudeCode)?.bridge == .acp)
        #expect(model.tests[.claudeCode] == .connected)
        #expect(model.testedAt[.claudeCode] != nil)
        #expect(model.setup(of: .claudeCode) == .tested(.connected))
        #expect(model.problems[.claudeCode] == nil)
    }

    @Test("The test after it tells when somebody has to sign in, and why it did not answer", arguments: [
        (ProviderError.signInRequired(.claudeCode), ProviderTest.signInRequired),
        (.rpcError(code: ProviderError.toolFailure, message: "It broke."), .failed(message: "It broke.")),
    ])
    func outcomes(failure: ProviderError, test: ProviderTest) async {
        let (model, _) = adapterModel(agent: { StubAgent(.claudeCode, failure: failure) })
        await model.refresh()
        await model.installAdapter(of: .claudeCode)
        #expect(model.tests[.claudeCode] == test)
        #expect(model.setup(of: .claudeCode) == .tested(test))
    }

    @Test("When npm fails nothing is switched to and nothing is tested")
    func installFails() async {
        let starts = Mutex(0)
        let (model, registry) = adapterModel(
            agent  : { starts.withLock { $0 += 1 }; return StubAgent(.claudeCode) },
            install: { _, _ throws(InstallError) in throw .npmNotFound }
        )
        await model.refresh()
        await model.installAdapter(of: .claudeCode)
        #expect(model.tests[.claudeCode] == nil)
        #expect(starts.withLock { $0 } == 0)
        #expect(await registry.profile(for: .claudeCode)?.bridge == .claudeCLI)

        let message = InstallError.npmNotFound.localizedDescription
        #expect(model.setup(of: .claudeCode) == .failed(message: message, fix: "brew install node"))
        #expect(model.problems[.claudeCode] == message)
    }

    @Test("What the person changed while npm ran stays, and is not tested for them")
    func changedMeanwhile() async {
        let npm = Npm()
        let (model, registry) = adapterModel(install: { adapter, version throws(InstallError) in
            await npm.run(adapter, version)
            return "/bin/adapter"
        })
        await model.refresh()
        let work = Task { await model.installAdapter(of: .claudeCode) }
        await wait { !npm.commands.isEmpty }
        await model.save(ProviderProfile(provider: .claudeCode, bridge: .claudeCLI, executable: "/bin/zsh"))
        npm.finish()
        await work.value
        #expect(await registry.profile(for: .claudeCode)?.executable == "/bin/zsh")
        #expect(model.tests[.claudeCode] == nil)
        #expect(model.setup(of: .claudeCode) == .ready)
    }

    @Test("Switching to an adapter that is there tests it too, and back to the CLI forgets what came of it")
    func switches() async {
        let (model, registry) = adapterModel()
        await model.refresh()
        await model.useAdapter(of: .claudeCode)
        #expect(await registry.profile(for: .claudeCode)?.bridge == .acp)
        #expect(model.tests[.claudeCode] == .connected)

        await model.reset(.claudeCode)
        #expect(await registry.profile(for: .claudeCode)?.bridge == .claudeCLI)
        #expect(model.tests[.claudeCode] == nil)
        #expect(model.setup(of: .claudeCode) == .ready)
    }

    // MARK: - Updates

    private func agent(
        version  : String?,
        bridge   : ProviderProfile.BridgeKind = .acp,
        arguments: [String] = []
    ) -> ProviderAgent {
        var profile = ACPAdapterRecommendation.recommendation(for: .claudeCode)?.makeACPProfile()
            ?? ProviderProfile(provider: .claudeCode, executable: "claude")
        profile.bridge    = bridge
        profile.arguments = arguments
        let result = ProviderDiscoveryResult(
            provider: .claudeCode, bridge: bridge, displayName: "Claude", executable: "adapter", resolvedPath: "/bin/adapter", status: .ready
        )
        return ProviderAgent(result: result, profile: profile, adapterPath: "/bin/adapter", adapterVersion: version)
    }

    @Test("An update is offered only when npm has a newer version for certain", arguments: [
        ("1.2.2", "1.2.3", true),
        ("1.2.3-rc.1", "1.2.3", true),
        ("1.2.3", "1.2.3", false),
        ("1.3.0", "1.2.3", false),
        // Not known here, or not there.
        (nil, "1.2.3", false),
        ("nightly", "1.2.3", false),
        ("1.2.2", nil, false),
        ("1.2.2", "latest", false),
    ] as [(String?, String?, Bool)])
    func updates(installed: String?, latest: String?, isOffered: Bool) async {
        let (model, _) = adapterModel(latest: latest)
        let agent = agent(version: installed)
        #expect(model.update(for: agent) == nil)

        await model.checkForUpdates(of: [.claudeCode: agent])
        #expect(model.update(for: agent) == (isOffered ? ACPAdapterVersion(latest ?? "") : nil))
        // Installed, it is no longer offered, before npm is asked again.
        #expect(model.update(for: self.agent(version: latest)) == nil)
    }

    @Test("Nothing is offered for one that is not in use or was changed, as an update would undo that")
    func keepsTheirs() async {
        let (model, _) = adapterModel(latest: "9.0.0")
        await model.checkForUpdates(of: [.claudeCode: agent(version: "1.0.0")])
        #expect(model.update(for: agent(version: "1.0.0")) != nil)
        #expect(model.update(for: agent(version: "1.0.0", bridge: .claudeCLI)) == nil)
        #expect(model.update(for: agent(version: "1.0.0", arguments: ["--mine"])) == nil)
    }

    @Test("What is agreed to is that very version, and npm is asked for it")
    func updatePlan() async throws {
        let npm = Npm()
        npm.finish()
        let (model, _) = adapterModel(latest: "1.2.3", install: { adapter, version throws(InstallError) in
            await npm.run(adapter, version)
            return "/bin/adapter"
        })
        let agent = agent(version: "1.2.2")
        await model.checkForUpdates(of: [.claudeCode: agent])
        let plan = try #require(model.planInstall(of: agent))
        #expect(plan.version == "1.2.2 → 1.2.3")

        await model.installAdapter(of: .claudeCode, version: plan.update)
        #expect(npm.commands == [plan.command])
    }
}
#endif
