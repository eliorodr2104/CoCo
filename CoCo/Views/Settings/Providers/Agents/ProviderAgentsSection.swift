#if os(macOS)
import SwiftUI

/// The agents on this Mac, each with what there is to know of it. One is open at a time, under its own line.
struct ProviderAgentsSection: View {

    let model  : ProviderListModel
    let onSetUp: () -> Void

    @Binding
    var openProvider: ModelProvider?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsSection(
            title : "Agents",
            footer: "None is started until you test it or open a chat."
        ) {
            ProviderTallyView(tally: ProviderTally(ProviderAgent.order.compactMap(model.badge)))
            ProviderActionButton(title: "Refresh", isBusy: model.list.phase != .ready) {
                Task { await model.refresh() }
            }
            .help("Look for the agents on this Mac again")
        } content: {
            ForEach(ProviderAgent.order) { provider in
                ProviderAgentCard(
                    provider: provider,
                    model   : model,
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
