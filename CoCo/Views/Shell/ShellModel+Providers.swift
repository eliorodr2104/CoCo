#if os(macOS)
import AppKit

/// Which providers the model picker offers. It reads what is kept here: opening it looks for nothing.
extension ShellModel {

    /// What can be chatted with, as far as is known. An agent tells whether somebody is signed in only once it is
    /// started, so one that is on this Mac is offered until it says that nobody is.
    nonisolated static func offeredProviders(
        agents   : [ModelProvider: ProviderAgent]?,
        signedOut: Set<ModelProvider>,
        servers  : [APIProfileKind: CLIProxyConfiguration]
    ) -> [ModelProvider] {
        ModelProvider.allCases.filter { provider in
            if let kind = APIProfileKind(provider: provider) {
                guard let server = servers[kind], server.isInUse, server.strandedKeyOrigin == nil else { return false }

                return server.hasUsableKey || !kind.needsKey
            }
            guard !signedOut.contains(provider) else { return false }
            // Not looked for yet.
            guard let agents else { return true }

            return agents[provider]?.availability == .ready
        }
    }

    /// Looks again whenever the person comes back to a window, from Settings or from another app.
    func followProviders() {
        // Both for as long as the app runs, as this model is.
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshProvidersSoon() }
        }
        center.addObserver(forName: ComposerModelPopover.providersRequested, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.services.requestedSettingsTab = .providers }
        }
    }

    /// Offers the API profiles that are in use, with the models their servers listed, beside the agents.
    func offerAPIProfiles() {
        for profile in services.apiProfiles {
            conversation.composer.catalogues[profile.kind.provider] = profile.configuration.offeredModels
        }
        offerProviders()
        refreshProvidersSoon()
    }

    /// The choice that is made stays, also when its provider is no longer offered.
    private func offerProviders() {
        let offered = Self.offeredProviders(
            agents   : agents,
            signedOut: signedOutProviders,
            servers  : Dictionary(uniqueKeysWithValues: services.apiProfiles.map { ($0.kind, $0.configuration) })
        )
        guard conversation.composer.offeredProviders != offered else { return }

        conversation.composer.offeredProviders = offered
    }

    private func refreshProvidersSoon() {
        providerRefresh?.cancel()
        providerRefresh = Task { [weak self] in await self?.refreshProviders() }
    }

    /// Looks for the agents as Settings does, off the main actor and starting none of them.
    func refreshProviders() async {
        await services.restoration?.value
        let known = signedOutProviders
        let found = await ProviderAgent.discover(through: services.acpRegistry, diagnostics: services.diagnostics)
        guard !Task.isCancelled else { return }

        for provider in known {
            // A signed out agent is let go of: one that is connected was started since, as by a test in Settings.
            let isConnected = found[provider]?.connection?.isReady == true
            let isChanged   = agents.map { $0[provider]?.profile != found[provider]?.profile } ?? false
            if isConnected || isChanged { signedOutProviders.remove(provider) }
        }
        agents = found
        offerProviders()
    }

    // MARK: Turns

    func noteAnswer(in id: UUID) {
        guard let provider = provider(answering: id), signedOutProviders.remove(provider) != nil else { return }

        offerProviders()
    }

    /// Stops offering the agent when what the chat was told is to sign in to it.
    func noteFailure(in id: UUID) {
        guard let provider = provider(answering: id), APIProfileKind(provider: provider) == nil else { return }

        Task {
            // ponytail: the error itself does not leave the conversation, only its words do. Have `onTurnFailed` carry
            // it when that can change.
            let events = try? await source.events(inConversation: id, from: .distantPast, before: .distantFuture, limit: 8)
            guard let failure = events?.last(where: { $0.type == .executionFailed }),
                  failure.detail?.hasPrefix("Sign in to \(provider.title) ") == true else { return }

            signedOutProviders.insert(provider)
            offerProviders()
        }
    }

    private func provider(answering id: UUID) -> ModelProvider? {
        sidebar.project(holding: id)?.threads.first { $0.id == id }?.provider
    }
}
#endif
