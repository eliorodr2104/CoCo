#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import CoCo

/// Connecting through an ACP adapter from the onboarding. npm is not run and no agent of this Mac's is started.
@MainActor
struct OnboardingACPTests {

    typealias InstallError = ACPAdapterInstaller.InstallError

    private nonisolated final class Log: Sendable {
        private let lines = Mutex<[String]>([])
        var all: [String] { lines.withLock { $0 } }
        func note(_ line: String) { lines.withLock { $0.append(line) } }
    }

    private func makeModel(
        failure: ProviderError? = nil,
        log    : Log = Log(),
        error  : InstallError? = nil
    ) -> OnboardingViewModel {
        let registry = ProviderRegistry(
            profiles     : ProviderProfile.defaultProfiles,
            clientFactory: { profile, _, _ in
                log.note("start \(profile.executable)")
                return StubAgent(profile.provider, failure: failure)
            }
        )
        let model = OnboardingViewModel(services: .isolated(registry: registry), stateURL: nil) { adapter, version throws(InstallError) in
            log.note(adapter.installCommand(of: version))
            if let error { throw error }

            return "/bin/adapter"
        }
        model.phase    = .detail(.codex)
        model.profiles = ProviderProfile.defaultProfiles
        model.discoveryByProvider[.codex] = ProviderDiscoveryResult(
            provider    : .codex,
            bridge      : .codexCLI,
            displayName : "Codex CLI",
            executable  : "codex",
            resolvedPath: "/opt/homebrew/bin/codex",
            status      : .ready
        )
        return model
    }

    private func outcome(of model: OnboardingViewModel) async -> OnboardingViewModel.HandshakeState? {
        for _ in 0 ..< 500 {
            guard model.handshakeByProvider[.codex] ?? .idle == .idle || model.handshakeByProvider[.codex] == .checking else { break }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return model.handshakeByProvider[.codex]
    }

    @Test("Connect shows the command first, then installs, switches and verifies by itself")
    func connects() async {
        let log   = Log()
        let model = makeModel(log: log)
        model.connectWithACP(.codex)
        #expect(model.isACPInstallConfirmPresented)
        #expect(log.all.isEmpty)

        // Agreed to in the sheet.
        await model.installAndSwitchToACPAdapter(for: .codex)
        #expect(await outcome(of: model) == .ready(agentName: nil))
        #expect(log.all == ["npm install -g @agentclientprotocol/codex-acp", "start codex-acp"])
        #expect(model.profiles[.codex]?.bridge == .acp)
        #expect(model.acpSetup(of: .codex) == .tested(.connected))
        #expect(model.tileState(for: .codex) == .verified)
    }

    @Test("Verifying after it tells when somebody has to sign in, though no folder was chosen")
    func signIn() async {
        let model = makeModel(failure: .signInRequired(.codex))
        await model.installAndSwitchToACPAdapter(for: .codex)
        #expect(await outcome(of: model) == .needsLogin(message: "You need to sign in to Codex."))
        #expect(model.acpSetup(of: .codex) == .tested(.signInRequired))
        #expect(model.tileState(for: .codex) == .needsLogin)
    }

    @Test("When npm fails the CLI stays in use, nothing is verified, and Connect can be pressed again")
    func fails() async {
        let log   = Log()
        let model = makeModel(log: log, error: .npmNotFound)
        await model.installAndSwitchToACPAdapter(for: .codex)
        #expect(model.acpSetup(of: .codex) == .failed(message: InstallError.npmNotFound.localizedDescription, fix: "brew install node"))
        #expect(model.handshakeByProvider[.codex] ?? .idle == .idle)
        #expect(await model.services.acpRegistry.profile(for: .codex)?.bridge == .codexCLI)
        #expect(log.all == ["npm install -g @agentclientprotocol/codex-acp"])
        #expect(model.footerAction == .connectACP && model.isFooterActionEnabled)

        model.connectWithACP(.codex)
        #expect(model.acpSetup(of: .codex) == .ready)
    }

    @Test("An adapter that is there is switched to and verified without asking")
    func switches() async {
        let log   = Log()
        let model = makeModel(log: log)
        model.installedACPAdapterPaths[.codex] = "/bin/adapter"
        model.connectWithACP(.codex)
        #expect(!model.isACPInstallConfirmPresented)
        #expect(await outcome(of: model) == .ready(agentName: nil))
        #expect(log.all == ["start codex-acp"])
    }

    @Test("The CLI can be verified instead, and stays the way it is started")
    func cli() async {
        let log   = Log()
        let model = makeModel(log: log)
        model.verifyConnection(for: .codex)
        #expect(await outcome(of: model) == .ready(agentName: nil))
        #expect(log.all == ["start codex"])
        #expect(await model.services.acpRegistry.profile(for: .codex)?.bridge == .codexCLI)
    }
}
#endif
