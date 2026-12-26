import Foundation

/// A configured CLIProxyAPI endpoint or credential-pool account stored without secrets.
nonisolated struct CLIProxyAccount: Sendable, Hashable, Codable, Identifiable {

    static let primaryID = "primary"

    var id             : String
    var label          : String
    var baseURLString  : String
    /// The `CLIProxyEndpoint.origin` this account's saved API key belongs to; nil when none is saved.
    var keyOrigin      : String?
    var isEnabled      : Bool
    var weight         : Int
    var pinnedAuthIndex: String?

    init(
        id             : String = UUID().uuidString,
        label          : String,
        baseURLString  : String,
        keyOrigin      : String? = nil,
        isEnabled      : Bool = true,
        weight         : Int = 1,
        pinnedAuthIndex: String? = nil
    ) {
        self.id              = id
        self.label           = label
        self.baseURLString   = baseURLString
        self.keyOrigin       = keyOrigin
        self.isEnabled       = isEnabled
        self.weight          = max(weight, 1)
        self.pinnedAuthIndex = pinnedAuthIndex
    }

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
