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
    /// Origin the saved CLIProxyAPI management key belongs to; nil when none is saved.
    var managementKeyOrigin  : String?
    var routingStrategy      : CLIProxyRoutingStrategy?
    var fixedAccountID       : String?
    var accounts             : [CLIProxyAccount]?
    var prefersStreaming     : Bool?
    var requestTimeoutSeconds: Double?
    var maxRetryAttempts     : Int?
    var showInModelPicker    : Bool?
    var exportEnvKeyToCLIs   : Bool?

    var usedRunner: APIRunner { runner ?? .claude }

    /// Chats can be sent to it.
    var isInUse: Bool { isEnabled && endpoint != nil }

    var effectiveShowInModelPicker: Bool { showInModelPicker ?? true }
    var effectiveExportEnvKeyToCLIs: Bool { exportEnvKeyToCLIs ?? true }
    var isOfferedInPicker: Bool { isInUse && effectiveShowInModelPicker }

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

    /// Returns configured pool accounts, or synthesizes the primary account from `baseURLString` and `keyOrigin`.
    var effectiveAccounts: [CLIProxyAccount] {
        if let accounts, !accounts.isEmpty {
            return accounts
        }
        guard !baseURLString.isEmpty else { return [] }
        return [
            CLIProxyAccount(
                id           : CLIProxyAccount.primaryID,
                label        : "Primary",
                baseURLString: baseURLString,
                keyOrigin    : keyOrigin,
                isEnabled    : isEnabled,
                weight       : 1
            ),
        ]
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
