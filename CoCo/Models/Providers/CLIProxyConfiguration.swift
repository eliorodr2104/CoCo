import Foundation

/// What CoCo remembers about a server chats can go to, CLIProxyAPI or another `APIProfileKind`. The API key is not
/// here: it is in the Keychain, under the server it was given for.
nonisolated struct CLIProxyConfiguration: Sendable, Codable, Equatable {

    var isEnabled     = false
    var baseURLString = ""
    /// The `CLIProxyEndpoint.origin` the saved API key belongs to; nil when none is saved.
    var keyOrigin     : String?
    var lastTestedAt  : Date?
    /// Nil in files of earlier versions, as is `modelIDs`.
    var runner        : APIRunner?
    /// What the server listed when it was last tested, to choose from in a chat.
    var modelIDs      : [String]?
    /// Chats go to the server over HTTP, with no command line tool in between. An earlier version ignores this and goes
    /// on with `runner`, where a new `APIRunner` would make the whole file unreadable to it.
    var connectsDirectly     : Bool?
    /// Origin the saved CLIProxyAPI management key belongs to; nil when none is saved.
    var managementKeyOrigin  : String?
    var routingStrategy      : CLIProxyRoutingStrategy?
    var fixedAccountID       : String?
    var accounts             : [CLIProxyAccount]?
    var prefersStreaming     : Bool?
    var requestTimeoutSeconds: Double?
    var maxRetryAttempts     : Int?
    var exportEnvKeyToCLIs   : Bool?

    var usedRunner: APIRunner { runner ?? .claude }
    var isDirect  : Bool { connectsDirectly ?? false }

    /// Chats can be sent to it.
    var isInUse: Bool { isEnabled && endpoint != nil }

    /// Off unless asked for: the person's own Claude and Codex, and whatever they start, have no business with the key.
    var effectiveExportEnvKeyToCLIs: Bool { exportEnvKeyToCLIs ?? false }

    /// The person's own Claude and Codex are started with the key in their environment.
    var exportsKeyToCLIs: Bool { isInUse && effectiveExportEnvKeyToCLIs && hasUsableKey }

    /// Until the server has listed its models, the choice is left to the tool.
    var offeredModels: [ModelInfo] {
        let ids = modelIDs ?? []
        return (ids.isEmpty ? [""] : ids).map { CLIProxyModel(id: $0).info }
    }

    var endpoint: CLIProxyEndpoint? {
        try? CLIProxyEndpoint(baseURLString)
    }

    /// The saved API key may be sent to the current server.
    var hasUsableKey: Bool {
        keyOrigin != nil && keyOrigin == endpoint?.origin
    }

    /// The server the saved API key was given for, when that is not the current one.
    var strandedKeyOrigin: String? {
        hasUsableKey ? nil : keyOrigin
    }

    var hasUsableManagementKey: Bool {
        managementKeyOrigin != nil && managementKeyOrigin == endpoint?.origin
    }

    var strandedManagementKeyOrigin: String? {
        hasUsableManagementKey ? nil : managementKeyOrigin
    }

    var effectiveRoutingStrategy: CLIProxyRoutingStrategy {
        routingStrategy ?? .sessionAffinity
    }

    /// There is a choice of who answers: only a direct connection goes to more than one account.
    var canChooseRouting: Bool {
        isDirect && effectiveAccounts.count(where: \.isEnabled) > 1
    }

    var effectivePrefersStreaming: Bool {
        prefersStreaming ?? true
    }

    var effectiveTimeoutSeconds: Double {
        let raw = requestTimeoutSeconds ?? 120
        guard raw.isFinite else { return 120 }
        return min(max(raw, 5), 600)
    }

    var effectiveMaxRetries: Int {
        min(max(maxRetryAttempts ?? 2, 0), 5)
    }

    /// The accounts chats are shared among. The primary one is the server itself: its address and key are always those
    /// above, whatever was saved with the others.
    var effectiveAccounts: [CLIProxyAccount] {
        guard var accounts, !accounts.isEmpty else {
            guard !baseURLString.isEmpty else { return [] }

            return [
                CLIProxyAccount(
                    id           : CLIProxyAccount.primaryID,
                    label        : "Primary",
                    baseURLString: baseURLString,
                    keyOrigin    : keyOrigin
                ),
            ]
        }
        if let index = accounts.firstIndex(where: { $0.id == CLIProxyAccount.primaryID }) {
            accounts[index].baseURLString = baseURLString
            accounts[index].keyOrigin     = keyOrigin
        }
        return accounts
    }

    /// The state before anything was asked of the server.
    var restingState: CLIProxyConnectionState {
        guard !baseURLString.isEmpty else { return .unconfigured }
        guard isEnabled else { return .disabled }

        do {
            _ = try CLIProxyEndpoint(baseURLString)
            return .notTested
        } catch {
            return .failed(message: error.localizedDescription)
        }
    }
}
