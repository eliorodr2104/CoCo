#if os(macOS)
import Foundation

/// Which agents can use a server, by the way CoCo reaches them.
nonisolated struct MCPServerReach: Sendable, Equatable {

    enum State: Sendable, Equatable {
        case usable
        /// Each agent says so when it connects, and is not given the server otherwise.
        case ifSupported(String)
        case off
        case unsupported(String)
        case invalid(String)
    }

    struct Agent: Sendable, Equatable, Identifiable {
        let name : String
        let state: State

        var id: String { name }

        var words: String {
            switch state {
            case .usable:                "Can use it"
            case .ifSupported(let kind): "Can use it if the agent supports \(kind) servers"
            case .off:                   "Off"
            case .unsupported(let kind): "Can’t use \(kind) servers"
            case .invalid(let reason):   reason
            }
        }
    }

    let agents: [Agent]

    /// `servers` are all there are: which one is in the way of another is known only together.
    init(
        of server : MCPServerConfig,
        in servers: [MCPServerConfig]
    ) {
        let bridges: [(ProviderProfile.BridgeKind, String)] = [
            (.acp, "ACP agents"), (.claudeCLI, "Claude Code CLI"), (.codexCLI, "Codex CLI"),
        ]
        agents = bridges.map { bridge, name in
            let found = MCPServerResolver.resolve(global: servers, project: [], bridge: bridge)
                .first { $0.id == server.id }?.state ?? .disabled
            let kind = server.transport.kindTitle
            let state: State = switch (found, server.transport) {
            // Codex reaches an address over streamable HTTP alone.
            case (.active, .sse) where bridge == .codexCLI:            .unsupported(kind)
            case (.active, _) where bridge == .acp && server.isRemote: .ifSupported(kind)
            case (.active, _):                                         .usable
            case (.disabled, _):                                       .off
            case (.unsupported, _):                                    .unsupported(kind)
            case (.invalid(let reason), _):                            .invalid(reason)
            }
            return Agent(name: name, state: state)
        }
    }

    /// In a few words, for the row that is closed.
    var summary: String {
        if agents.contains(where: { if case .invalid = $0.state { true } else { false } }) { return "Needs attention" }

        let sure  = agents.count { $0.state == .usable }
        let maybe = agents.count { if case .ifSupported = $0.state { true } else { false } }
        guard sure + maybe > 0 else { return "Off" }

        return "\(maybe > 0 ? "Up to " : "")\(sure + maybe) of \(agents.count) agents"
    }
}

nonisolated extension MCPServerConfig.Transport {

    /// Where it runs, or how it is reached.
    var kindTitle: String {
        switch self {
        case .stdio: "Local"
        case .http:  "HTTP"
        case .sse:   "SSE"
        }
    }

    /// The whole command, or the address.
    var endpointText: String {
        switch self {
        case .stdio(let command, let args, _):     ([command] + args).joined(separator: " ")
        case .http(let url, _), .sse(let url, _): url.absoluteString
        }
    }

    /// Its variables or headers, by name alone.
    var valueNames: [String] {
        switch self {
        case .stdio(_, _, let env):                       env.keys.sorted()
        case .http(_, let headers), .sse(_, let headers): headers.keys.sorted()
        }
    }
}
#endif
