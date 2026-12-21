import Foundation

/// Resolves effective MCP servers for a `(provider bridge, project)` pair by merging global
/// defaults with per-project overrides keyed by `MCPServerConfig.id` (`COCO-005`).
nonisolated enum MCPServerResolver {

    struct EffectiveServer: Sendable, Hashable, Identifiable {

        enum Source: String, Sendable, Hashable {
            case global
            case projectOverride
        }

        enum State: Sendable, Hashable {
            case active
            case disabled
            case unsupported(reason: String)
            case invalid(reason: String)
        }

        let config: MCPServerConfig
        let source: Source
        let state : State

        var id: UUID { config.id }

        var isActive: Bool {
            if case .active = state { true } else { false }
        }
    }

    static func resolve(
        global      : [MCPServerConfig],
        project     : [MCPServerConfig],
        bridge      : ACPAgentProfile.BridgeKind,
        capabilities: ACPAgentCapabilities? = nil
    ) -> [EffectiveServer] {
        var merged: [UUID: (config: MCPServerConfig, source: EffectiveServer.Source)] = [:]
        for server in global {
            merged[server.id] = (server, .global)
        }
        for override in project {
            merged[override.id] = (override, .projectOverride)
        }

        let ordered = merged.values.sorted { lhs, rhs in
            let nameOrder = lhs.config.name.localizedStandardCompare(rhs.config.name)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return lhs.config.id.uuidString < rhs.config.id.uuidString
        }

        var seenNames = Set<String>()
        return ordered.map { entry in
            let config = entry.config
            let source = entry.source
            let normalizedName = config.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

            guard !normalizedName.isEmpty else {
                return EffectiveServer(
                    config: config,
                    source: source,
                    state : .invalid(reason: "Server name is empty.")
                )
            }
            guard seenNames.insert(normalizedName).inserted else {
                return EffectiveServer(
                    config: config,
                    source: source,
                    state : .invalid(reason: "Duplicate server name.")
                )
            }
            guard config.isEnabled else {
                return EffectiveServer(
                    config: config,
                    source: source,
                    state : .disabled
                )
            }

            if let validationError = validate(transport: config.transport) {
                return EffectiveServer(
                    config: config,
                    source: source,
                    state : .invalid(reason: validationError)
                )
            }

            if bridge == .codexCLI {
                return EffectiveServer(
                    config: config,
                    source: source,
                    state : .unsupported(reason: "Codex CLI bridge does not inject session MCP configs.")
                )
            }

            if let capabilities {
                switch config.transport {
                case .http where !capabilities.supportsMCPHTTP:
                    return EffectiveServer(
                        config: config,
                        source: source,
                        state : .unsupported(reason: "Agent does not advertise HTTP MCP support.")
                    )
                case .sse where !capabilities.supportsMCPSSE:
                    return EffectiveServer(
                        config: config,
                        source: source,
                        state : .unsupported(reason: "Agent does not advertise SSE MCP support.")
                    )
                default:
                    break
                }
            }

            return EffectiveServer(
                config: config,
                source: source,
                state : .active
            )
        }
    }

    private static func validate(transport: MCPServerConfig.Transport) -> String? {
        switch transport {
        case .stdio(let command, _, _):
            if command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Stdio command cannot be empty."
            }
            return nil
        case .http(let url, _), .sse(let url, _):
            guard let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  url.host != nil else {
                return "Endpoint URL must use http or https with a host."
            }
            return nil
        }
    }
}
