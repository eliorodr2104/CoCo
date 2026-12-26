#if os(macOS)
import AppKit

/// Which providers the model picker offers. It reads what is kept here: opening it looks for nothing.
extension ShellModel {

    /// What can be chatted with, as far as is known. An agent tells whether somebody is signed in only once it is
    /// started, so one that is on this Mac is offered until it says that nobody is, or until the person turns it off.
    nonisolated static func offeredProviders(
        agents   : [ModelProvider: ProviderAgent]?,
        signedOut: Set<ModelProvider>,
        disabled : Set<ModelProvider> = [],
        servers  : [APIProfileKind: CLIProxyConfiguration]
    ) -> [ModelProvider] {
        ModelProvider.allCases.filter { provider in
            if let kind = APIProfileKind(provider: provider) {
                guard let server = servers[kind], server.isInUse, server.strandedKeyOrigin == nil else { return false }

                return server.hasUsableKey || !kind.needsKey
            }
            guard !signedOut.contains(provider), !disabled.contains(provider) else { return false }
            // Not looked for yet.
            guard let agents else { return true }

            return agents[provider]?.availability == .ready
        }
    }

    /// Looks again whenever something happens that can sign somebody in or out, and at no other time.
    func followProviders() {
        // Both for as long as the app runs, as this model is.
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.services.authWatcher.note(.windowBecameKey) }
        }
        center.addObserver(forName: ComposerModelPopover.providersRequested, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.services.requestedSettingsTab = .providers }
        }
        let watcher = services.authWatcher
        terminals.onHide = { watcher.note(.terminalClosed) }
        Task { [registry = services.terminals] in
            await registry.setOnEnd { watcher.note(.terminalClosed) }
        }
        Task { [weak self, readings = watcher.readings] in
            for await reading in readings { self?.take(reading) }
        }
    }

    private func take(_ reading: ProviderAuthReading) {
        signedOutProviders.subtract(reading.signedIn)
        signedOutProviders.formUnion(reading.signedOut)
        conversation.retryPreopening(with: reading.signedIn)
        refreshProvidersSoon()
    }

    /// Offers the API profiles that are in use, with the models their servers listed, beside the agents.
    func offerAPIProfiles() {
        for profile in services.apiProfiles {
            conversation.composer.catalogues[profile.kind.provider] = profile.configuration.offeredModels
        }
        offerProviders()
        refreshProvidersSoon()
    }

    /// Takes the agents that were turned off out of the picker, and has those turned on again looked for.
    func followDisabledProviders() {
        offerProviders()
        refreshProvidersSoon()
    }

    /// The choice that is made stays, also when its provider is no longer offered.
    private func offerProviders() {
        let offered = Self.offeredProviders(
            agents   : agents,
            signedOut: signedOutProviders,
            disabled : services.appPreferences.disabledProviders,
            servers  : Dictionary(uniqueKeysWithValues: services.apiProfiles.map { ($0.kind, $0.configuration) })
        )
        guard conversation.composer.offeredProviders != offered else { return }

        conversation.composer.offeredProviders = offered
    }

    private func refreshProvidersSoon() {
        providerRefresh?.cancel()
        providerRefresh = Task { [weak self] in await self?.refreshProviders() }
    }

    /// Looks for the agents as Settings does, off the main actor and starting none of them. Those that are turned off
    /// are not looked for.
    func refreshProviders() async {
        await services.restoration?.value
        let known = signedOutProviders
        let found = await ProviderAgent.discover(
            through    : services.acpRegistry,
            diagnostics: services.diagnostics,
            except     : services.appPreferences.disabledProviders
        )
        guard !Task.isCancelled else { return }

        for provider in known {
            // A signed out agent is let go of: one that is connected now and was not was started since, as by a test in
            // Settings.
            let isConnected = found[provider]?.connection?.isReady == true && agents?[provider]?.isLive != true
            let isChanged   = agents.map { $0[provider]?.profile != found[provider]?.profile } ?? false
            if isConnected || isChanged { signedOutProviders.remove(provider) }
        }
        agents = found
        offerProviders()
        leaveDisabledProvider()
    }

    // MARK: Turns

    func noteAnswer(in id: UUID) {
        guard let provider = sidebar.project(holding: id)?.threads.first(where: { $0.id == id })?.provider,
              signedOutProviders.remove(provider) != nil else { return }

        offerProviders()
        services.authWatcher.note(.answered(provider))
    }

    /// Stops offering the agent when nobody is signed in to it. The words of a failure count for nothing.
    func noteFailure(_ failure: TurnFailure) {
        let provider = failure.provider
        guard failure.isSignedOut, APIProfileKind(provider: provider) == nil else { return }

        signedOutProviders.insert(provider)
        // It was let go of with the turn.
        agents?[provider]?.connection = nil
        offerProviders()
        services.authWatcher.note(.signInRequired(provider))
    }
}
#endif
