#if os(macOS)
/// How far each part of a server is set up.
nonisolated struct APIProfileSteps: Sendable, Equatable {

    let server    : ProviderStep.State
    let key       : ProviderStep.State
    let connection: ProviderStep.State
    /// The key for the limits of the accounts. Chats do without it, so it is never what comes next.
    let management: ProviderStep.State

    init(
        kind         : APIProfileKind,
        configuration: CLIProxyConfiguration,
        state        : CLIProxyConnectionState,
        limits       : CLIProxyLimitsLoadState = .idle
    ) {
        let hasServer = configuration.endpoint != nil
        let waits     = configuration.strandedKeyOrigin != nil || (kind.needsKey && !configuration.hasUsableKey)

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
