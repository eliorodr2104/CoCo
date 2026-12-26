#if os(macOS)
extension CLIProxyStore {

    var badge: ProviderBadge {
        ProviderBadge(configuration: configuration, state: state, needsKey: kind.needsKey)
    }
}
#endif
