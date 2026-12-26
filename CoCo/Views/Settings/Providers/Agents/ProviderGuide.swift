#if os(macOS)
import Foundation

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

        var symbol: String {
            switch self {
            case .setUp:          "wand.and.stars"
            case .refresh:        "arrow.clockwise"
            case .test:           "antenna.radiowaves.left.and.right"
            case .installAdapter: "arrow.down.circle"
            case .useAdapter:     "point.3.connected.trianglepath.dotted"
            }
        }

        /// It only looks again: a symbol is enough. What changes something says so in words.
        var isPlain: Bool {
            switch self {
            case .refresh, .test:                      true
            case .setUp, .installAdapter, .useAdapter: false
            }
        }
    }

    let badge  : ProviderBadge
    /// Empty for one that cannot be taken to a chat.
    let steps  : [ProviderStep]
    /// Shown on one line.
    let next   : String
    /// Who answered and when, after it.
    var detail : String?
    /// All that was said by one that failed.
    var output : String?
    /// For the person to run.
    var command: String?
    let action : Action

    init(
        agent   : ProviderAgent,
        test    : ProviderTest?,
        testedAt: Date? = nil
    ) {
        let badge = ProviderBadge(availability: agent.availability, test: test, isLive: agent.isLive)
        self.badge = badge
        steps      = Self.steps(to: badge, test: test)

        switch badge {
        case .notSetUp:
            next   = "Not in chats yet. You can store its key."
            action = .setUp

        case .notFound where agent.isUsingAdapter:
            next    = "Its ACP adapter is missing."
            command = agent.adapter?.installCommand
            action  = .installAdapter

        case .notFound where agent.adapterPath != nil:
            next   = "Its ACP adapter is on this Mac."
            action = .useAdapter

        case .notFound:
            command = ProviderInstallCommand.command(for: agent.provider)
            next    = command == nil
                ? "Install \(agent.provider.title), then check again."
                : "Run this, then check again."
            action  = .refresh

        case .notRunnable:
            next   = "macOS won’t run this file. Choose another below."
            action = .refresh

        case .signInRequired:
            command = agent.result.loginHint
            next    = command == nil
                ? "Sign in with its own app, then test again"
                : "Sign in with this command, then test again"
            action  = .test

        case .failed:
            let failure = if case .failed(let message)? = test { ProviderFailure(message) } else { ProviderFailure("") }
            next   = failure.line
            output = failure.output
            action = .test

        case .checking:
            next   = "Checking connection…"
            action = .test

        case .connected where test == .connected:
            next   = "Connected and signed in"
            detail = [
                [agent.result.displayName, agent.version].compactMap(\.self).joined(separator: " "),
                testedAt?.formatted(date: .omitted, time: .shortened),
            ]
            .compactMap(\.self)
            .joined(separator: " · ")
            action = .test

        case .connected:
            next   = "Connected. Test to check who is signed in."
            action = .test

        case .ready, .on, .disabled, .keyRequired, .originMismatch:
            next   = "Found on this Mac. Not tested yet."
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
        case .connected where test == .connected: states = [.done, .done, .done]
        // Found, and nobody knows yet whether somebody is signed in.
        default:                             states = [.done, .current, .upcoming]
        }
        // What kept it from answering need not be who is signed in.
        return zip(["Install", badge == .failed ? "Connect" : "Sign in", "Chat"], states).map(ProviderStep.init)
    }
}
#endif
