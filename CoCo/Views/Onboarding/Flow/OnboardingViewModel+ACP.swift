#if os(macOS)
import Foundation

/// Connecting a CLI through its ACP adapter: install it when it is not there, switch to it, and verify it.
extension OnboardingViewModel {

    /// The adapter that would connect an installed CLI natively, until the provider is set up on ACP.
    func offeredACPAdapter(for provider: ModelProvider) -> ACPAdapterRecommendation? {
        guard discoveryByProvider[provider]?.status == .ready,
              let profile = profiles[provider], profile.bridge != .acp else { return nil }

        return ACPAdapterRecommendation.recommendation(for: provider)
    }

    /// Connecting over ACP comes before verifying: switching afterwards would throw the check away.
    func isACPNextStep(for provider: ModelProvider) -> Bool {
        offeredACPAdapter(for: provider) != nil && primaryAction(for: provider) == .verify
    }

    /// How far connecting `provider` through its adapter is.
    func acpSetup(of provider: ModelProvider) -> ACPSetupPhase {
        let phase = adapterStateByProvider[provider] ?? .ready
        guard case .tested = phase else { return phase }

        return switch handshakeByProvider[provider] ?? .idle {
        case .idle:                .ready
        case .checking:            .tested(.checking)
        case .ready:               .tested(.connected)
        case .needsLogin:          .tested(.signInRequired)
        case .failed(let message): .tested(.failed(message: message))
        }
    }

    /// Connects the provider over its recommended ACP adapter. When npm has to install it, the command is shown first
    /// and nothing runs until the person says so there.
    func connectWithACP(_ provider: ModelProvider) {
        guard !acpSetup(of: provider).isInstalling else { return }

        // What was found out about the CLI says nothing about the adapter.
        cancelRunningVerification()
        handshakeByProvider[provider]    = .idle
        adapterStateByProvider[provider] = nil
        if installedACPAdapterPaths[provider] == nil {
            isACPInstallConfirmPresented = true
        } else {
            Task { await switchToACPAdapter(for: provider) }
        }
    }

    /// Starts the agent through the adapter that is there from now on, and verifies that right away.
    func switchToACPAdapter(for provider: ModelProvider) async {
        guard let recommendation = ACPAdapterRecommendation.recommendation(for: provider) else { return }

        if handshakeByProvider[provider] == .checking {
            cancelRunningVerification()
        }
        adapterStateByProvider[provider] = .switching
        do {
            try await services.acpRegistry.setProfile(recommendation.makeACPProfile())
        } catch {
            adapterStateByProvider[provider] = .failed(message: error.localizedDescription)
            return
        }
        handshakeByProvider[provider] = .idle
        await refreshDiscovery()
        adapterStateByProvider[provider] = .tested(.checking)
        // Only one check runs at a time: one the person asked for elsewhere meanwhile is not called off.
        guard !handshakeByProvider.values.contains(.checking) else { return }

        verifyConnection(for: provider)
    }

    /// Runs npm: only once the person has seen the command and agreed to it.
    func installAndSwitchToACPAdapter(for provider: ModelProvider) async {
        guard let recommendation = ACPAdapterRecommendation.recommendation(for: provider),
              !acpSetup(of: provider).isInstalling else { return }

        adapterStateByProvider[provider] = .installing
        let before = await services.acpRegistry.profile(for: provider)
        do {
            installedACPAdapterPaths[provider] = try await installAdapter(recommendation, nil)
        } catch {
            adapterStateByProvider[provider] = .failed(message: error.localizedDescription, fix: error.fixCommand)
            return
        }
        // Another executable chosen meanwhile stays the one in use.
        guard await services.acpRegistry.profile(for: provider) == before else {
            adapterStateByProvider[provider] = nil
            return
        }
        await switchToACPAdapter(for: provider)
    }
}
#endif
