#if os(macOS)
import SwiftUI

/// How an agent or a server stands, in a word or two and at most one colour.
nonisolated enum ProviderBadge: Sendable, Hashable, CaseIterable {

    case checking
    /// It answered: to a test, or as chats go through it now.
    case connected
    /// Found on this Mac, and not asked anything yet.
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
        test        : ProviderTest?,
        isLive      : Bool = false
    ) {
        self = switch (availability, test) {
        case (.notConfigured, _):            .notSetUp
        case (.missing, _):                  .notFound
        case (.notExecutable, _):            .notRunnable
        case (_, .checking?):                .checking
        case (_, .connected?):               .connected
        case (_, .signInRequired?):          .signInRequired
        case (_, .failed?):                  .failed
        case (.needsLogin, nil):             .signInRequired
        case (.ready, nil):                  isLive ? .connected : .ready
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
        case .connected:                                          .connected
        case .notTested:                                          .on
        }
    }

    var title: String {
        switch self {
        case .checking:       "Checking"
        case .connected:      "Connected"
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

    /// So that no state is told by its colour alone.
    var symbol: String {
        switch self {
        case .checking:             "ellipsis.circle"
        case .connected:            "checkmark.circle.fill"
        case .ready:                "checkmark.circle"
        case .on, .notFound:        "circle.dashed"
        case .signInRequired:       "person.crop.circle.badge.exclamationmark"
        case .keyRequired:          "key.fill"
        case .originMismatch:       "key.slash"
        case .notRunnable:          "exclamationmark.triangle.fill"
        case .failed:               "xmark.circle.fill"
        case .disabled:             "pause.circle"
        case .notSetUp:             "plus.circle.dashed"
        }
    }

    /// Nil for what is neither good news nor a fault.
    var color: Color? {
        switch self {
        case .connected, .ready:                                          .green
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
