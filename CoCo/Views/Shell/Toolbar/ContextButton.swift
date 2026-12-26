#if os(macOS)
import SwiftUI

/// The ring in the toolbar, and the usage it opens.
struct ContextButton: View {

    /// From here on the plan is worth a look.
    private static let planWarning = 0.8

    let conversation: ConversationViewModel
    let limits      : ProviderLimits?
    let loadWeek    : () async -> UsageWeek?
    /// Asks for limits the app is not told by itself, when the usage opens.
    let askForLimits: () async -> Void
    let onSettings  : () -> Void
    var cliProxyLimitsState: CLIProxyLimitsLoadState? = nil
    var cliProxyRouting    : CLIProxyRoutingStrategy? = nil
    var cliProxyHasMgmtKey : Bool = false
    var onRefreshCLIProxy  : (() -> Void)? = nil

    @Binding
    var isPresented: Bool

    var body: some View {
        let selection = conversation.composer.modelSelection
        let provider  = selection.provider
        // Another agent begins with nothing, before its first message too.
        let usage     = conversation.sessionUsage[conversation.conversationID].flatMap { $0.provider == provider ? $0 : nil }
        let context   = usage?.context(for: selection.model) ?? .waiting
        let proxyWarns: Bool = {
            guard let state = cliProxyLimitsState else { return false }
            if provider == .cliProxy {
                if state.isAuthError { return true }
                guard let summary = state.snapshot?.summary else { return false }
                if summary.authenticationFailureAccounts > 0 || summary.quotaExhaustedAccounts > 0 { return true }
                if let remaining = summary.availableCapacityFraction, (1 - remaining) > Self.planWarning { return true }
                return false
            }
            guard let accounts = state.snapshot?.accounts else { return false }
            let matching = CLIProxyPooledLimits.build(from: accounts).filter { $0.modelProvider == provider }
            return matching.contains { group in
                group.windows.contains { (1 - $0.remainingFraction) > Self.planWarning }
            }
        }()
        let warns     = (limits?.windows.contains { $0.used > Self.planWarning } == true) || proxyWarns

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
                provider           : provider,
                model              : conversation.composer.title(of: selection),
                usage              : usage,
                context            : context,
                limits             : limits,
                loadWeek           : loadWeek,
                onSettings         : {
                    isPresented = false
                    onSettings()
                },
                cliProxyLimitsState: cliProxyLimitsState,
                cliProxyRouting    : cliProxyRouting,
                cliProxyHasMgmtKey : cliProxyHasMgmtKey,
                cliProxyModelID    : selection.model,
                onRefreshCLIProxy  : onRefreshCLIProxy
            )
            .task { await askForLimits() }
        }
    }
}
#endif
