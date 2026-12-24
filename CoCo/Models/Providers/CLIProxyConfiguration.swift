import Foundation

/// What CoCo remembers about the person's CLIProxyAPI server. The API key is not here: it is in the Keychain,
/// under the server it was given for.
nonisolated struct CLIProxyConfiguration: Sendable, Codable, Equatable {

    /// Where CLIProxyAPI listens unless told otherwise. Only shown as a hint, never used by itself.
    static let suggestedBaseURL = "http://127.0.0.1:8317"

    var isEnabled     = false
    var baseURLString = ""
    /// The `CLIProxyEndpoint.origin` the saved API key belongs to; nil when none is saved.
    var keyOrigin     : String?
    var lastTestedAt  : Date?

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
