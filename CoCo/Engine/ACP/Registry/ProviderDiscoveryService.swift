import Foundation

/// Discovers local provider executables off the main actor without running shells or mutating
/// external provider configurations (`COCO-002`).
nonisolated enum ProviderDiscoveryService {

    @concurrent
    static func discover(
        profiles: [ModelProvider: ProviderProfile]
    ) async -> [ProviderDiscoveryResult] {
        ModelProvider.allCases.map { provider in
            guard let profile = profiles[provider] else {
                return ProviderDiscoveryResult(
                    provider    : provider,
                    bridge      : nil,
                    displayName : provider.title,
                    executable  : "",
                    resolvedPath: nil,
                    status      : .unsupported
                )
            }
            return probe(profile: profile)
        }
    }

    static func probe(profile: ProviderProfile) -> ProviderDiscoveryResult {
        #if os(macOS)
        let executable = profile.executable.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !executable.isEmpty else {
            return ProviderDiscoveryResult(
                provider    : profile.provider,
                bridge      : profile.bridge,
                displayName : profile.displayName,
                executable  : executable,
                resolvedPath: nil,
                status      : .missing,
                loginHint   : profile.loginHint
            )
        }
        if let resolved = StdioACPTransport.resolveExecutable(executable) {
            return ProviderDiscoveryResult(
                provider    : profile.provider,
                bridge      : profile.bridge,
                displayName : profile.displayName,
                executable  : executable,
                resolvedPath: resolved,
                status      : .ready,
                loginStatus : .unknown,
                loginHint   : profile.loginHint
            )
        }
        // Check if an explicit path exists without execute permission.
        if executable.contains("/") {
            let expanded = (executable as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath: expanded) {
                return ProviderDiscoveryResult(
                    provider    : profile.provider,
                    bridge      : profile.bridge,
                    displayName : profile.displayName,
                    executable  : executable,
                    resolvedPath: expanded,
                    status      : .inaccessible,
                    loginStatus : .unknown,
                    loginHint   : profile.loginHint
                )
            }
        }
        return ProviderDiscoveryResult(
            provider    : profile.provider,
            bridge      : profile.bridge,
            displayName : profile.displayName,
            executable  : executable,
            resolvedPath: nil,
            status      : .missing,
            loginStatus : .unknown,
            loginHint   : profile.loginHint
        )
        #else
        return ProviderDiscoveryResult(
            provider    : profile.provider,
            bridge      : profile.bridge,
            displayName : profile.displayName,
            executable  : profile.executable,
            resolvedPath: nil,
            status      : .unsupported,
            loginHint   : profile.loginHint
        )
        #endif
    }
}
