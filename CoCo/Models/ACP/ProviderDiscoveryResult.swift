import Foundation

/// Read-only discovery snapshot for a configured provider executable (`COCO-002`).
nonisolated struct ProviderDiscoveryResult: Sendable, Hashable, Identifiable {

    enum Status: String, Sendable, Hashable {
        case ready
        case missing
        case inaccessible
        case unsupported
    }

    enum LoginStatus: String, Sendable, Hashable {
        case unknown
        case authenticated
        case required
    }

    let provider    : ModelProvider
    let bridge      : ProviderProfile.BridgeKind?
    let displayName : String
    let executable  : String
    let resolvedPath: String?
    let status      : Status
    let loginStatus : LoginStatus
    let loginHint   : String?

    var id: ModelProvider { provider }

    init(
        provider    : ModelProvider,
        bridge      : ProviderProfile.BridgeKind?,
        displayName : String,
        executable  : String,
        resolvedPath: String?,
        status      : Status,
        loginStatus : LoginStatus = .unknown,
        loginHint   : String? = nil
    ) {
        self.provider     = provider
        self.bridge       = bridge
        self.displayName  = displayName
        self.executable   = executable
        self.resolvedPath = resolvedPath
        self.status       = status
        self.loginStatus  = loginStatus
        self.loginHint    = loginHint
    }
}
