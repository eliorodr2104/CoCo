#if os(macOS)
import SwiftUI

/// How an agent or a server stands, in a word or two and at most one colour.
nonisolated enum ProviderBadge: Sendable, Hashable, CaseIterable {

    case checking
    case ready
    /// A server that is in use and was not asked anything since CoCo was opened.
    case on
    case signInRequired
    case keyRequired
    /// The saved key was given for another server than the one in use.
    case originMismatch
    case notRunnable
    case failed
    case notFound
    case disabled
    case notSetUp

    /// Of an agent. What a test found is newer than what looking for it did.
    init(
        availability: ProviderAvailability,
        test        : ProviderTest?
    ) {
        self = switch (availability, test) {
        case (.notConfigured, _):            .notSetUp
        case (.missing, _):                  .notFound
        case (.notExecutable, _):            .notRunnable
        case (_, .checking?):                .checking
        case (_, .connected?):               .ready
        case (_, .signInRequired?):          .signInRequired
        case (_, .failed?):                  .failed
        case (.needsLogin, nil):             .signInRequired
        case (.ready, nil):                  .ready
        }
    }

    /// Of a server chats can go to.
    init(
        configuration: CLIProxyConfiguration,
        state        : CLIProxyConnectionState,
        needsKey     : Bool
    ) {
        self = switch state {
        case .unconfigured:                                       .notSetUp
        case .disabled:                                           .disabled
        // Whatever a test said, chats wait until this is settled.
        case _ where configuration.strandedKeyOrigin != nil:      .originMismatch
        case .checking:                                           .checking
        case .failed:                                             .failed
        case _ where needsKey && !configuration.hasUsableKey:     .keyRequired
        case .connected:                                          .ready
        case .notTested:                                          .on
        }
    }

    var title: String {
        switch self {
        case .checking:       "Checking"
        case .ready:          "Ready"
        case .on:             "On"
        case .signInRequired: "Needs Sign In"
        case .keyRequired:    "Needs Key"
        case .originMismatch: "Key Mismatch"
        case .notRunnable:    "Can’t Start"
        case .failed:         "Can’t Connect"
        case .notFound:       "Not Found"
        case .disabled:       "Disabled"
        case .notSetUp:       "Not Set Up"
        }
    }

    /// Nil for what is neither good news nor a fault.
    var color: Color? {
        switch self {
        case .ready:                                                      .green
        case .signInRequired, .keyRequired, .originMismatch, .notRunnable: .orange
        case .failed:                                                     .red
        case .checking, .on, .notFound, .disabled, .notSetUp:             nil
        }
    }

    /// The person has something to do before it can be used.
    var needsAttention: Bool { color == .orange || color == .red }

    /// There is nothing there to use yet.
    var isAbsent: Bool { self == .notFound || self == .notSetUp }
}
#endif
