#if os(macOS)
import SwiftUI

/// The agents on this Mac, each with what there is to know of it. One is open at a time, under its own line.
struct ProviderAgentsSection: View {

    let model   : ProviderListModel
    /// Those the person turned off.
    var disabled: Set<ModelProvider> = []
    var onToggle: (_ provider: ModelProvider, _ isOn: Bool) -> Void = { _, _ in }
    let onSetUp : () -> Void

    @Binding
    var openProvider: ModelProvider?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsSection(
            title : "Agents",
            footer: "None is started until you test it or open a chat. Turned off, an agent is left out of new chats."
        ) {
            ProviderTallyView(tally: model.tally(disabled: disabled))
        } content: {
            ForEach(ProviderAgent.order) { provider in
                ProviderAgentCard(
                    provider: provider,
                    model   : model,
                    badge   : model.badge(of: provider, disabled: disabled),
                    isOn    : Binding(get: { !disabled.contains(provider) }, set: { onToggle(provider, $0) }),
                    isOpen  : openProvider == provider,
                    onOpen  : { openProvider = openProvider == provider ? nil : provider },
                    onSetUp : onSetUp
                )
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.32), value: openProvider)
        .animation(reducesMotion ? nil : .smooth(duration: 0.32), value: model.list.phase)
    }
}
#endif
