#if os(macOS)
/// Which parts a server has, and how far each is set up.
nonisolated struct APIProfileSteps: Sendable, Equatable {

    let server    : ProviderStep.State
    let key       : ProviderStep.State
    let connection: ProviderStep.State
    /// The key for the limits of the accounts. Chats do without it, so it is never what comes next.
    let management: ProviderStep.State

    // What only some servers have. The rest is there for all of them, and stays in place from one to the next.
    /// CLIProxyAPI can do without a tool to run in, which is settled with its accounts.
    let hasRunner    : Bool
    let hasManagement: Bool
    /// There is nothing to share or to count before there is a server.
    let hasAccounts  : Bool
    /// The server the saved key was given for, when it is another one.
    let earlierServer: String?

    init(
        kind         : APIProfileKind,
        configuration: CLIProxyConfiguration,
        state        : CLIProxyConnectionState,
        limits       : CLIProxyLimitsLoadState = .idle
    ) {
        let hasServer = configuration.endpoint != nil
        let waits     = configuration.strandedKeyOrigin != nil || (kind.needsKey && !configuration.hasUsableKey)

        hasRunner     = kind != .cliProxy
        hasManagement = kind == .cliProxy
        hasAccounts   = kind == .cliProxy && hasServer
        earlierServer = configuration.strandedKeyOrigin

        server = hasServer ? .done : .current
        key    = if configuration.hasUsableKey {
            .done
        } else if configuration.strandedKeyOrigin != nil {
            .attention
        } else {
            hasServer && kind.needsKey ? .current : .upcoming
        }
        connection = switch state {
        case .connected:                                .done
        case .failed where hasServer:                   .failed
        case _ where configuration.isInUse && !waits:   .current
        default:                                        .upcoming
        }
        management = if configuration.strandedManagementKeyOrigin != nil {
            .attention
        } else if configuration.hasUsableManagementKey {
            limits.isAuthError ? .failed : .done
        } else {
            .upcoming
        }
    }
}
#endif
