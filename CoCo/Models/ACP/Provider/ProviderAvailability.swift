import SwiftUI

/// What CoCo can honestly say about a provider from discovery and the live connection, if any.
nonisolated enum ProviderAvailability: Sendable, Hashable {

    case ready
    case needsLogin
    case missing
    case notExecutable
    case notConfigured

    init(
        result    : ProviderDiscoveryResult?,
        connection: ProviderConnectionState? = nil
    ) {
        switch result?.status {
        case .none, .unsupported: self = .notConfigured
        case .missing:            self = .missing
        case .inaccessible:       self = .notExecutable
        case .ready:
            var needsLogin = result?.loginStatus == .required
            if case .failed(let reason) = connection {
                needsLogin = needsLogin
                    || reason.contains("-32000")
                    || reason.localizedCaseInsensitiveContains("auth")
                    || reason.localizedCaseInsensitiveContains("log in")
                    || reason.localizedCaseInsensitiveContains("login")
                    || reason.localizedCaseInsensitiveContains("sign in")
            }
            self = needsLogin ? .needsLogin : .ready
        }
    }

    var title: String {
        switch self {
        case .ready:         "Ready"
        case .needsLogin:    "Needs login"
        case .missing:       "Missing"
        case .notExecutable: "Not executable"
        case .notConfigured: "Not configured"
        }
    }

    var color: Color {
        switch self {
        case .ready:                      .green
        case .needsLogin, .notExecutable: .orange
        case .missing:                    .red
        case .notConfigured:              .secondary
        }
    }

    static func bridgeBadge(
        for provider: ModelProvider,
        bridge      : ProviderProfile.BridgeKind?
    ) -> String {
        switch bridge {
        case .acp:                  "ACP"
        case .claudeCLI, .codexCLI: "CLI"
        case .openAICompatible:     "Direct"
        case nil:                   provider == .ollama ? "Local" : "API"
        }
    }
}
