import Foundation

/// Why there are no limits to show, or only old ones: what it is, and what to do about it, each in a few plain words.
/// Codes and what the server itself said are kept for whoever asks for them.
nonisolated struct PoolIssue: Hashable, Sendable {

    enum Weight: Hashable, Sendable {
        /// Nothing went wrong: something is still to be set up.
        case note
        /// It may be over by itself.
        case warning
        /// It goes on until the person does something.
        case fault
    }

    let title : String
    var fix   : String?
    var detail: String?
    var weight = Weight.warning

    /// Nil when the limits are there, or are being asked for.
    init?(
        configuration: CLIProxyConfiguration,
        state        : CLIProxyLimitsLoadState
    ) {
        if configuration.endpoint == nil {
            self.init(title: "Save the server address first", weight: .note)
        } else if !configuration.isEnabled {
            self.init(title: "Turn on “\(SettingsItem.proxyServer.title)” to see account limits", weight: .note)
        } else if configuration.strandedManagementKeyOrigin != nil {
            self.init(title: "Management key saved for another server", fix: "Confirm it for this one, or enter a new key.", weight: .warning)
        } else if !configuration.hasUsableManagementKey {
            self.init(title: "Add a management key to see limits", weight: .note)
        } else if let said = state.errorMessage {
            if let cause = state.cause {
                self.init(cause, said: said)
            } else {
                self.init(title: "The management key could not be read", fix: "Enter it again.", detail: said, weight: .fault)
            }
        } else {
            return nil
        }
    }

    init(
        _ error: CLIProxyError,
        said   : String? = nil
    ) {
        detail = said ?? error.localizedDescription
        switch error {
        case .unauthorized(status: 403, _):
            title  = "The server refused this Mac"
            fix    = "Allow remote management there. After several wrong keys, wait 30 minutes."
            weight = .fault
        case .unauthorized:
            title  = "Management key rejected"
            fix    = "Replace it to avoid a 30-minute lockout."
            weight = .fault
        case .managementUnavailable:
            title  = "Management is off on this server"
            fix    = "Set a management key in the server’s config, then refresh."
            weight = .fault
        case .unreachable:
            title  = "Server unreachable"
            fix    = "Check that CLIProxyAPI is running, then refresh."
        case .timedOut:
            title  = "The server took too long to answer"
            fix    = "Refresh in a moment."
        case .rateLimited, .http(status: 429):
            title  = "Too many requests"
            fix    = "Wait a minute, then refresh."
        case .redirected:
            title  = "The server has moved"
            fix    = "Save its new address."
            weight = .fault
        case .http, .serviceUnavailable:
            title  = "The server had a problem"
            fix    = "Refresh in a moment, or check its log."
        case .tooLarge, .notAModelList, .invalidResponse:
            title  = "The server gave an unexpected answer"
            fix    = "Check that the address is a CLIProxyAPI server."
        case .cancelled:
            title  = "The check was interrupted"
            fix    = "Refresh to try again."
        case .quotaExhausted, .noUsableAccount:
            title  = "No account can answer now"
            fix    = "Refresh once one of them has reset."
        }
    }

    private init(
        title : String,
        fix   : String? = nil,
        detail: String? = nil,
        weight: Weight
    ) {
        self.title  = title
        self.fix    = fix
        self.detail = detail
        self.weight = weight
    }
}
