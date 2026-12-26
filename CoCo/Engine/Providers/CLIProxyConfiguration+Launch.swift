#if os(macOS)
import Foundation

/// How the command line tool of a profile is started so that it talks to the profile's server and to no other.
nonisolated extension CLIProxyConfiguration {

    /// Which tool, and where it is. Without the address or the key: this one may be shown and compared.
    func agentProfile(
        of kind     : APIProfileKind,
        through tool: ProviderProfile?
    ) -> ProviderProfile {
        ProviderProfile(
            provider   : kind.provider,
            bridge     : usedRunner.bridge,
            displayName: kind.title,
            executable : tool?.executable ?? "",
            arguments  : tool?.arguments ?? [],
            environment: tool?.environment ?? [:]
        )
    }

    /// The same, ready to start. The key is only in the environment (or resolved lazily by Keychain reference
    /// for `.direct`), and only when it was saved for this very server.
    /// `secret` reads the Keychain; it is not asked when nothing can be started.
    func launchProfile<Failure: Error>(
        of kind     : APIProfileKind,
        through tool: ProviderProfile?,
        secret      : (String) throws(Failure) -> String
    ) throws(ProviderError) -> ProviderProfile {
        let name = kind.title
        guard !baseURLString.isEmpty else {
            throw .notReady("\(name) has no server address. Add it in Settings → Providers.")
        }
        guard isEnabled else {
            throw .notReady("\(name) is off. Turn it on in Settings → Providers.")
        }
        let endpoint: CLIProxyEndpoint
        do {
            endpoint = try CLIProxyEndpoint(baseURLString)
        } catch {
            throw .notReady("The address of \(name) cannot be used. \(error.localizedDescription)")
        }
        if let earlier = strandedKeyOrigin {
            throw .notReady(
                "The API key saved for \(earlier) is not sent to \(endpoint.origin). "
                    + "Confirm it for this server, or enter another, in Settings → Providers."
            )
        }

        if usedRunner == .direct {
            return try directLaunchProfile(of: kind, primaryEndpoint: endpoint, secret: secret)
        }

        guard let tool else {
            throw .notReady("\(usedRunner.title) is not available to run \(name).")
        }

        var key: String?
        if hasUsableKey {
            do {
                key = try secret(CLIProxyKeychain.ref(for: endpoint.origin, scope: kind.keychainScope))
            } catch {
                throw .notReady("The API key of \(name) could not be read. \(error.localizedDescription)")
            }
        }

        var profile = agentProfile(of: kind, through: tool)
        switch usedRunner {
            case .claude:
                profile.environment.merge(Self.claudeEnvironment(endpoint: endpoint, key: key)) { $1 }
            case .codex:
                profile.modelProvider = CodexModelProvider(
                    name   : name,
                    baseURL: endpoint.baseURL.appending(path: "v1"),
                    envKey : key == nil ? nil : CodexModelProvider.keyVariable
                )
                profile.environment[CodexModelProvider.keyVariable] = key
            case .direct:
                break
        }
        return profile
    }

    private func directLaunchProfile<Failure: Error>(
        of kind        : APIProfileKind,
        primaryEndpoint: CLIProxyEndpoint,
        secret         : (String) throws(Failure) -> String
    ) throws(ProviderError) -> ProviderProfile {
        let name = kind.title
        let configuredAccounts = effectiveAccounts
        guard !configuredAccounts.isEmpty else {
            throw .notReady("\(name) has no server address. Add it in Settings → Providers.")
        }

        var launchAccounts: [CLIProxyDirectLaunchConfig.Account] = []
        for account in configuredAccounts {
            let accountEndpoint: CLIProxyEndpoint
            do {
                accountEndpoint = try CLIProxyEndpoint(account.baseURLString)
            } catch {
                throw .notReady("The address of \(account.label) cannot be used. \(error.localizedDescription)")
            }
            if account.isEnabled, let earlier = account.strandedKeyOrigin {
                throw .notReady(
                    "The API key saved for \(earlier) is not sent to \(accountEndpoint.origin). "
                        + "Confirm it for this server, or enter another, in Settings → Providers."
                )
            }
            var keyRef: String?
            if account.isEnabled, account.hasUsableKey {
                let ref = CLIProxyKeychain.ref(for: accountEndpoint.origin, scope: account.keychainScope(for: kind))
                // Verify the key is readable before starting a direct session, without embedding it in the profile.
                do {
                    _ = try secret(ref)
                } catch {
                    throw .notReady("The API key of \(name) could not be read. \(error.localizedDescription)")
                }
                keyRef = ref
            }
            launchAccounts.append(CLIProxyDirectLaunchConfig.Account(
                id             : account.id,
                label          : account.label,
                baseURLString  : accountEndpoint.baseURL.absoluteString,
                origin         : accountEndpoint.origin,
                keyRef         : keyRef,
                isEnabled      : account.isEnabled,
                weight         : account.weight,
                pinnedAuthIndex: account.pinnedAuthIndex
            ))
        }

        if launchAccounts.isEmpty {
            launchAccounts.append(CLIProxyDirectLaunchConfig.Account(
                id             : CLIProxyAccount.primaryID,
                label          : "Primary",
                baseURLString  : primaryEndpoint.baseURL.absoluteString,
                origin         : primaryEndpoint.origin,
                keyRef         : nil,
                isEnabled      : isEnabled,
                weight         : 1,
                pinnedAuthIndex: nil
            ))
        }

        guard launchAccounts.contains(where: \.isEnabled) else {
            throw .notReady("All accounts for \(name) are disabled. Enable one in Settings → Providers.")
        }

        var profile = agentProfile(of: kind, through: nil)
        profile.directConfig = CLIProxyDirectLaunchConfig(
            accounts             : launchAccounts,
            routingStrategy      : effectiveRoutingStrategy,
            fixedAccountID       : fixedAccountID,
            prefersStreaming     : effectivePrefersStreaming,
            requestTimeoutSeconds: effectiveTimeoutSeconds,
            maxRetryAttempts     : effectiveMaxRetries
        )
        return profile
    }

    private static func claudeEnvironment(
        endpoint: CLIProxyEndpoint,
        key     : String?
    ) -> [String: String] {
        [
            "ANTHROPIC_BASE_URL"  : endpoint.baseURL.absoluteString,
            // Never empty: without one Claude would send the person's own Claude login to this server.
            "ANTHROPIC_AUTH_TOKEN": key ?? "no-key",
            // Else the `env` of the person's or the project's Claude settings wins over both of the above, and the
            // key goes to the server named there.
            "CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST": "1",
            // Inherited, these would be sent along, or lead to another server.
            "ANTHROPIC_API_KEY"       : "",
            "ANTHROPIC_CUSTOM_HEADERS": "",
            "CLAUDE_CODE_OAUTH_TOKEN" : "",
            "CLAUDE_CODE_USE_BEDROCK" : "",
            "CLAUDE_CODE_USE_VERTEX"  : "",
            "CLAUDE_CODE_USE_FOUNDRY" : "",
        ]
    }
}
#endif
