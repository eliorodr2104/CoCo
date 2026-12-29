#if os(macOS)
/// How far connecting an agent through its ACP adapter is: installed, switched to, and tried out.
nonisolated enum ACPSetupPhase: Sendable, Equatable {

    /// Nothing runs until the person says so.
    case ready
    case installing
    case switching
    /// The agent is started through it now: what came of trying that, or that it is being tried.
    case tested(ProviderTest)
    /// It could not be installed or switched to. `fix` is a command that may put it right.
    case failed(message: String, fix: String? = nil)

    /// The adapter is being put in place. What the agent is started with is about to change.
    var isInstalling: Bool { self == .installing || self == .switching }

    var isBusy: Bool { isInstalling || self == .tested(.checking) }

    /// Shown on one line, under the steps.
    func title(for plan: ACPAdapterPlan) -> String {
        switch self {
        case .ready:                   "npm runs only when you click \(plan.actionTitle)"
        case .installing:              "Installing adapter…"
        case .switching:               plan.update == nil ? "Switching to ACP…" : "Restarting \(plan.adapter.provider.title)…"
        case .tested(.checking):       "Verifying connection…"
        case .tested(.connected):      "Connected and signed in"
        case .tested(.signInRequired): "Sign in with this command, then test again"
        case .tested(.failed(let message)), .failed(let message, _): ProviderFailure(message).line
        }
    }

    /// All that was said when it went wrong.
    var output: String? {
        switch self {
        case .tested(.failed(let message)), .failed(let message, _): ProviderFailure(message).output
        case .ready, .installing, .switching, .tested:               nil
        }
    }

    /// For the person to run in a terminal.
    func command(for plan: ACPAdapterPlan) -> String? {
        switch self {
        case .tested(.signInRequired):                 plan.adapter.loginHint
        case .failed(_, let fix):                      fix
        case .ready, .installing, .switching, .tested: nil
        }
    }

    var badge: ProviderBadge {
        switch self {
        case .ready:                                         .on
        case .installing, .switching, .tested(.checking):    .checking
        case .tested(.connected):                            .connected
        case .tested(.signInRequired):                       .signInRequired
        case .tested(.failed), .failed:                      .failed
        }
    }

    func steps(for plan: ACPAdapterPlan) -> [ProviderStep] {
        let states: [ProviderStep.State] = switch self {
        case .ready:                   [.upcoming, .upcoming, .upcoming]
        case .installing:              [.current, .upcoming, .upcoming]
        case .switching:               [.done, .current, .upcoming]
        case .tested(.checking):       [.done, .done, .current]
        case .tested(.connected):      [.done, .done, .done]
        case .tested(.signInRequired): [.done, .done, .attention]
        case .tested(.failed):         [.done, .done, .failed]
        case .failed:                  [.failed, .upcoming, .upcoming]
        }
        // One that is updated is in use already.
        let titles = plan.update == nil ? ["Install", "Switch to ACP", "Verify"] : ["Update", "Restart", "Verify"]
        return zip(titles, states).map(ProviderStep.init)
    }
}
#endif
