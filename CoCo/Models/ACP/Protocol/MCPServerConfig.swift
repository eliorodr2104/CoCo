import Foundation

/// MCP server definition passed to an ACP agent during `session/new`.
nonisolated struct MCPServerConfig: Sendable, Hashable, Codable, Identifiable {

    enum Transport: Sendable, Hashable, Codable {
        case stdio(command: String, args: [String], env: [String: String])
        case http(url: URL, headers: [String: String])
        case sse(url: URL, headers: [String: String])
    }

    let id       : UUID
    var name     : String
    var transport: Transport
    var isEnabled: Bool

    init(
        id       : UUID = UUID(),
        name     : String,
        transport: Transport,
        isEnabled: Bool = true
    ) {
        self.id        = id
        self.name      = name
        self.transport = transport
        self.isEnabled = isEnabled
    }

    /// Reached over HTTP or SSE, which an agent may not support.
    var isRemote: Bool {
        if case .stdio = transport { false } else { true }
    }

    /// The values of its variables or headers, any of which can be a secret.
    var secretValues: [String] {
        switch transport {
        case .stdio(_, _, let values), .http(_, let values), .sse(_, let values): Array(values.values)
        }
    }

    /// Encodes this server configuration in ACP v1 `session/new` `mcpServers` format.
    func acpJSONValue() -> JSONValue {
        switch transport {
        case .stdio(let command, let args, let env):
            let envArray: [JSONValue] = env
                .sorted { $0.key < $1.key }
                .map { key, value in
                    .object([
                        "name" : .string(key),
                        "value": .string(value),
                    ])
                }
            return .object([
                "name"   : .string(name),
                "command": .string(command),
                "args"   : .array(args.map(JSONValue.string)),
                "env"    : .array(envArray),
            ])

        case .http(let url, let headers):
            return Self.remoteJSONValue(
                type   : "http",
                name   : name,
                url    : url,
                headers: headers
            )

        case .sse(let url, let headers):
            return Self.remoteJSONValue(
                type   : "sse",
                name   : name,
                url    : url,
                headers: headers
            )
        }
    }

    private static func remoteJSONValue(
        type   : String,
        name   : String,
        url    : URL,
        headers: [String: String]
    ) -> JSONValue {
        let headerArray: [JSONValue] = headers
            .sorted { $0.key < $1.key }
            .map { key, value in
                .object([
                    "name" : .string(key),
                    "value": .string(value),
                ])
            }
        return .object([
            "type"   : .string(type),
            "name"   : .string(name),
            "url"    : .string(url.absoluteString),
            "headers": .array(headerArray),
        ])
    }
}
