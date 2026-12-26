#if os(macOS)
import SwiftUI

/// The ring in the toolbar, and the usage it opens.
struct ContextButton: View {

    /// From here on the plan is worth a look.
    private static let planWarning = 0.8

    let conversation: ConversationViewModel
    let limits      : ProviderLimits?
    /// See `UsagePopover.pool`.
    var pool        : CLIProxyStore?
    let loadWeek    : () async -> UsageWeek?
    /// Asks for limits the app is not told by itself, when the usage opens.
    let askForLimits: () async -> Void
    let onSettings  : () -> Void

    @Binding
    var isPresented: Bool

    var body: some View {
        let selection = conversation.composer.modelSelection
        let provider  = selection.provider
        // Another agent begins with nothing, before its first message too.
        let usage     = conversation.sessionUsage[conversation.conversationID].flatMap { $0.provider == provider ? $0 : nil }
        let context   = usage?.context(for: selection.model) ?? .waiting
        let warns     = limits?.windows.contains { $0.used > Self.planWarning } == true

        Button {
            isPresented.toggle()
        } label: {
            ContextRing(context: context, warnsOfPlan: warns)
        }
        .help("Context: \(UsageWording.context(context, of: provider))")
        .accessibilityLabel("Context and usage")
        .accessibilityValue(UsageWording.context(context, of: provider) + (warns ? ". The plan is nearly used up" : ""))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            UsagePopover(
                provider  : provider,
                model     : conversation.composer.title(of: selection),
                usage     : usage,
                context   : context,
                limits    : limits,
                pool      : pool,
                modelID   : selection.model,
                loadWeek  : loadWeek,
                onSettings: {
                    isPresented = false
                    onSettings()
                }
            )
            .task { await askForLimits() }
        }
    }
}
#endif
