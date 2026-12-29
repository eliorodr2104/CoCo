import Foundation

/// A configured CLIProxyAPI endpoint or credential-pool account stored without secrets.
nonisolated struct CLIProxyAccount: Sendable, Hashable, Codable, Identifiable {

    static let primaryID = "primary"

    let id           : String
    var label        : String
    var baseURLString: String
    /// The `CLIProxyEndpoint.origin` this account's saved API key belongs to; nil when none is saved.
    var keyOrigin    : String?
    var isEnabled = true

    var endpoint: CLIProxyEndpoint? {
        try? CLIProxyEndpoint(baseURLString)
    }

    var hasUsableKey: Bool {
        keyOrigin != nil && keyOrigin == endpoint?.origin
    }

    var strandedKeyOrigin: String? {
        hasUsableKey ? nil : keyOrigin
    }

    /// Primary keeps the legacy scope so existing Keychain entries remain valid.
    func keychainScope(for kind: APIProfileKind) -> String {
        id == Self.primaryID ? kind.keychainScope : "\(kind.keychainScope)-acct-\(id)"
    }
}
