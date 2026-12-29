#if os(macOS)
/// The list as the pane shows it once the person turned some of the agents off.
extension ProviderListModel {

    /// One that is off says so, whatever is known of it.
    func badge(of provider: ModelProvider, disabled: Set<ModelProvider>) -> ProviderBadge? {
        disabled.contains(provider) ? .disabled : badge(of: provider)
    }

    /// Only of the agents that are on.
    func tally(disabled: Set<ModelProvider>) -> ProviderTally {
        ProviderTally(ProviderAgent.order.filter { !disabled.contains($0) }.compactMap(badge))
    }
}
#endif
