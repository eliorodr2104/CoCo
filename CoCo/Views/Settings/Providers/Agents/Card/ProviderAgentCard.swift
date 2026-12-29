#if os(macOS)
import SwiftUI

/// An agent in the list, with what can be done about it under it once open.
struct ProviderAgentCard: View {

    let provider: ModelProvider
    let model   : ProviderListModel
    let badge   : ProviderBadge?
    let isOn    : Binding<Bool>
    let isOpen  : Bool
    let onOpen  : () -> Void
    let onSetUp : () -> Void

    var body: some View {
        let agent = model.list.agents[provider]

        VStack(spacing: 0) {
            ProviderAgentHeader(
                provider: provider,
                agent   : agent,
                badge   : badge,
                isOn    : isOn,
                isOpen  : isOpen,
                action  : onOpen
            )
            if isOpen, let agent {
                ProviderAgentDetail(agent: agent, model: model, onSetUp: onSetUp)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        .clipped()
        .settingsLanding(.agent(provider), cornerRadius: CoCoRadii.control)
        .onChange(of: badge) { old, new in
            // What came of a test is away from where the person is.
            if old == .checking, let new {
                AccessibilityNotification.Announcement("\(provider.title), \(new.title)").post()
            }
        }
    }
}
#endif
