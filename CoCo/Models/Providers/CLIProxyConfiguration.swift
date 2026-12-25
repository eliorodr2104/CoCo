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

    var usedRunner: APIRunner { runner ?? .claude }

    /// Chats can be sent to it.
    var isInUse: Bool { isEnabled && endpoint != nil }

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
