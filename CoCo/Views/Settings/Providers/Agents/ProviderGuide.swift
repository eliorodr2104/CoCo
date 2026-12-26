#if os(macOS)
/// The way from where an agent stands to a chat with it: the steps, what to do now, and the one button for it.
nonisolated struct ProviderGuide: Sendable, Equatable {

    enum Action: Sendable, Equatable {
        case setUp
        case refresh
        case test
        /// Installs the ACP adapter, once that is confirmed, and starts using it.
        case installAdapter
        /// Starts using the adapter that is there.
        case useAdapter

        var title: String {
            switch self {
            case .setUp:          "Set Up Agents…"
            case .refresh:        "Check Again"
            case .test:           "Test Connection"
            case .installAdapter: "Install & Connect…"
            case .useAdapter:     "Connect with ACP"
            }
        }
    }

    let badge  : ProviderBadge
    /// Empty for one that cannot be taken to a chat.
    let steps  : [ProviderStep]
    let next   : String
    /// For the person to run in a terminal.
    var command: String?
    let action : Action

    init(
        agent: ProviderAgent,
        test : ProviderTest?
    ) {
        let badge = ProviderBadge(availability: agent.availability, test: test)
        self.badge = badge
        steps      = Self.steps(to: badge, test: test)

        switch badge {
        case .notSetUp:
            next   = "CoCo can’t chat with it yet. You can store its key or address."
            action = .setUp

        case .notFound where agent.isUsingAdapter:
            next    = "Its ACP adapter is missing. CoCo installs it with npm, after you confirm."
            command = agent.adapter?.installCommand
            action  = .installAdapter

        case .notFound where agent.adapterPath != nil:
            next   = "Its ACP adapter is on this Mac. CoCo can start using it now."
            action = .useAdapter

        case .notFound:
            command = ProviderInstallCommand.command(for: agent.provider)
            next    = command == nil
                ? "Install \(agent.provider.title) on this Mac, then check again."
                : "Run this in a terminal, then check again."
            action  = .refresh

        case .notRunnable:
            next   = "macOS won’t run the file that was found. Choose another under Starts with."
            action = .refresh

        case .signInRequired:
            command = agent.result.loginHint
            next    = command == nil
                ? "Sign in with its own app, then test it."
                : "Run this in a terminal to sign in, then test it."
            action  = .test

        case .failed:
            next   = if case .failed(let message)? = test { message } else { "It did not answer." }
            action = .test

        case .checking:
            next   = "Starting it and asking whether you are signed in."
            action = .test

        case .ready where test == .connected:
            next   = "It answers and you are signed in. Start a chat to use it."
            action = .test

        case .ready, .on, .disabled, .keyRequired, .originMismatch:
            next   = "Found on this Mac. Start a chat, or test it first to see whether you are signed in."
            action = .test
        }
    }

    private static func steps(
        to badge: ProviderBadge,
        test    : ProviderTest?
    ) -> [ProviderStep] {
        let states: [ProviderStep.State]
        switch badge {
        case .notSetUp:                      return []
        case .notFound:                      states = [.current, .upcoming, .upcoming]
        case .notRunnable:                   states = [.attention, .upcoming, .upcoming]
        case .signInRequired:                states = [.done, .attention, .upcoming]
        case .failed:                        states = [.done, .failed, .upcoming]
        case .ready where test == .connected: states = [.done, .done, .done]
        // Found, and nobody knows yet whether somebody is signed in.
        default:                             states = [.done, .current, .upcoming]
        }
        // What kept it from answering need not be who is signed in.
        return zip(["Install", badge == .failed ? "Connect" : "Sign in", "Chat"], states).map(ProviderStep.init)
    }
}
#endif
