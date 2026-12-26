#if os(macOS)
/// How far each part of a server is set up.
nonisolated struct APIProfileSteps: Sendable, Equatable {

    let server    : ProviderStep.State
    let key       : ProviderStep.State
    let connection: ProviderStep.State

    init(
        kind         : APIProfileKind,
        configuration: CLIProxyConfiguration,
        state        : CLIProxyConnectionState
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
    }
}
#endif
