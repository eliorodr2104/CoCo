#if os(macOS)
import Foundation

/// The servers chats can go to. The onboarding sets up the very profiles Settings shows, so there is nothing to enter twice.
extension OnboardingViewModel {

    /// The API profile behind `provider`, for one that has no CLI of its own.
    func apiProfile(for provider: ModelProvider) -> CLIProxyStore? {
        services.apiProfiles.first { $0.kind.provider == provider }
    }

    /// Chats can go to it, as far as is known without asking it.
    static func isSetUp(_ profile: CLIProxyStore) -> Bool {
        let settings = profile.configuration
        return settings.isInUse && settings.strandedKeyOrigin == nil && (settings.hasUsableKey || !profile.kind.needsKey)
    }

    func hasSavedKey(for provider: ModelProvider) -> Bool {
        apiProfile(for: provider)?.configuration.hasUsableKey ?? savedAPIKeyProviders.contains(provider)
    }

    /// What is wrong with the address in the field, if anything.
    func endpointProblem(for provider: ModelProvider) -> String? {
        let text = endpoint(for: provider)
        guard apiProfile(for: provider) != nil else {
            return Self.endpointURL(text) == nil ? "Enter a full http:// or https:// address." : nil
        }
        do {
            _ = try CLIProxyEndpoint(text)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Keeps what was typed for `profile` and turns it on. False when it could not, and its screen tells why.
    @discardableResult
    func save(_ profile: CLIProxyStore) async -> Bool {
        let provider = profile.kind.provider
        // Read later, the earlier settings would take the place of these.
        await services.restoration?.value
        do {
            try profile.setBaseURL(endpoint(for: provider))
        } catch {
            handshakeByProvider[provider] = .failed(message: error.localizedDescription)
            return false
        }
        apiEndpoints[provider] = nil
        if !profile.configuration.isEnabled {
            profile.setEnabled(true)
        }
        guard hasKeyDraft(for: provider), let key = apiKeyDrafts[provider] else { return true }
        guard await profile.saveKey(key) else {
            handshakeByProvider[provider] = .failed(message: profile.keyError ?? "The API key could not be saved.")
            return false
        }
        apiKeyDrafts[provider] = ""
        if handshakeByProvider[provider] != .checking {
            handshakeByProvider[provider] = .idle
        }
        return true
    }

    /// Asks the server for its models, with the key that was typed or saved.
    func check(_ profile: CLIProxyStore) async -> HandshakeState {
        let provider = profile.kind.provider
        guard await save(profile) else { return handshakeByProvider[provider] ?? .idle }
        // A key is only ever sent to the server it was given for.
        guard Self.isSetUp(profile) else { return .needsLogin(message: "Enter the API key for this server.") }

        return switch await profile.probe() {
        case .connected(let models):                            .ready(agentName: models.count == 1 ? "1 model" : "\(models.count) models")
        case .failed(let message):                              .failed(message: message)
        case .unconfigured, .disabled, .notTested, .checking:   .idle
        }
    }
}
#endif
