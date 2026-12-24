#if os(macOS)
import Foundation

/// Where a provider stands, in plain words, and the one thing to do next.
nonisolated struct ProviderGuide: Sendable, Equatable {

    enum Action: Sendable, Equatable {
        case setUp
        case scanAgain
        /// Installs the ACP adapter, once that is confirmed, and starts using it.
        case installAdapter
        /// Starts using the adapter that is there.
        case useAdapter
        case copySignIn(command: String)

        var title: String {
            switch self {
            case .setUp:          "Set Up Agents…"
            case .scanAgain:      "Scan Again"
            case .installAdapter: "Install & Connect…"
            case .useAdapter:     "Connect with ACP"
            case .copySignIn:     "Copy Sign-In Command"
            }
        }
    }

    let state : String
    /// What there is to do, or what `action` does.
    let next  : String
    /// Nil when nothing is left to do.
    let action: Action?

    init(
        result            : ProviderDiscoveryResult,
        availability      : ProviderAvailability,
        hasAdapter        : Bool,
        isAdapterInstalled: Bool
    ) {
        let isUsingAdapter = hasAdapter && result.bridge == .acp

        switch availability {
        case .notConfigured:
            state  = "Not set up"
            next   = "CoCo can’t chat with it yet. You can store its key or address."
            action = .setUp

        case .missing where isUsingAdapter:
            state  = "Adapter not found"
            next   = "CoCo installs it with npm, after you confirm."
            action = .installAdapter

        case .missing where hasAdapter && isAdapterInstalled:
            state  = "Not connected"
            next   = "Its ACP adapter is on this Mac. CoCo can start using it now."
            action = .useAdapter

        case .missing:
            state  = "Not installed"
            next   = "Install \(result.provider.title) on this Mac, then scan again."
            action = .scanAgain

        case .notExecutable:
            state  = "Can’t be started"
            next   = "macOS won’t run the file that was found. Choose another in Advanced."
            action = .scanAgain

        case .needsLogin:
            state  = "Sign-in needed"
            next   = result.loginHint == nil
                ? "Sign in with its own app, then scan again."
                : "Run this command in a terminal, then start a new chat."
            action = result.loginHint.map(Action.copySignIn) ?? .scanAgain

        case .ready where hasAdapter && !isUsingAdapter:
            state  = "Ready"
            next   = isAdapterInstalled
                ? "Works through its CLI. ACP adds approvals in chat."
                : "Works through its CLI. ACP, installed with npm, adds approvals in chat."
            action = isAdapterInstalled ? .useAdapter : .installAdapter

        case .ready:
            state  = "Ready"
            next   = "Start a chat to use it. Sign-in is checked then."
            action = nil
        }
    }
}
#endif
