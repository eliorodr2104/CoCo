#if os(macOS)
import SwiftUI

/// Where the ACP adapter of an agent stands.
nonisolated enum ProviderAdapterState: Sendable, Hashable, CaseIterable {

    case inUse
    /// The agent is started through it, and it is not there.
    case missing
    case installed
    case notInstalled

    init(_ agent: ProviderAgent) {
        self = if agent.isUsingAdapter {
            // The person can have put another path in its place.
            agent.result.resolvedPath == nil ? .missing : .inUse
        } else {
            agent.adapterPath == nil ? .notInstalled : .installed
        }
    }

    var title: String {
        switch self {
        case .inUse:        "In Use"
        case .missing:      "Missing"
        case .installed:    "Installed"
        case .notInstalled: "Not Installed"
        }
    }

    /// What it is for, from where it stands.
    var role: String {
        switch self {
        case .inUse:        "Chats use it for streaming, approvals, MCP"
        case .missing:      "Chats wait until it is installed"
        case .installed:    "Adds streaming, approvals and MCP"
        case .notInstalled: "Adds streaming, approvals and MCP"
        }
    }

    /// Nil for what is neither good news nor a fault.
    var color: Color? {
        switch self {
        case .inUse:                    .green
        case .missing:                  .orange
        case .installed, .notInstalled: nil
        }
    }
}
#endif
