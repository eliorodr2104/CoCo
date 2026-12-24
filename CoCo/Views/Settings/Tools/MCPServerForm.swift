#if os(macOS)
import Foundation

/// What is written in Settings to add an MCP server.
nonisolated struct MCPServerForm: Sendable, Equatable {

    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case stdio = "Stdio"
        case http  = "HTTP"
        case sse   = "SSE"

        var id: String { rawValue }
    }

    struct Variable: Sendable, Equatable, Identifiable {
        let id   = UUID()
        var name  = ""
        var value = ""
    }

    var kind       = Kind.stdio
    var name       = ""
    var command    = ""
    var arguments  = ""
    var variables  : [Variable] = []
    var url        = ""
    var headerName  = "Authorization"
    var headerValue = ""

    /// The server to store, and what its Keychain references stand for. No secret is in the server itself.
    func result(
        id    : UUID,
        others: [MCPServerConfig]
    ) throws(MCPServerDraft.Problem) -> (server: MCPServerConfig, secrets: [String: String]) {
        let name = Self.trimmed(name)
        guard !name.isEmpty else { throw .nameMissing }
        guard !others.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { throw .nameTaken(name) }

        var secrets: [String: String] = [:]
        func reference(to secret: String, field: String) -> String {
            let ref = KeychainSecretStore.referenceKey(for: id, field: field)
            secrets[ref] = secret
            return ref
        }

        let transport: MCPServerConfig.Transport
        switch kind {
        case .stdio:
            let command = Self.trimmed(command)
            guard !command.isEmpty else { throw .endpointMissing }

            var environment: [String: String] = [:]
            for variable in variables {
                let key = Self.trimmed(variable.name)
                if key.isEmpty {
                    guard variable.value.isEmpty else { throw .secretNameMissing }
                    continue
                }
                guard environment[key] == nil, !key.contains(where: { $0 == "=" || $0 == "\0" || $0.isWhitespace }) else {
                    throw .variableInvalid(key)
                }
                environment[key] = variable.value.isEmpty ? "" : reference(to: variable.value, field: key)
            }
            transport = .stdio(command: command, args: try MCPServerDraft.words(in: arguments), env: environment)

        case .http, .sse:
            guard let url = MCPServerDraft.remoteURL(url) else { throw .endpointInvalid }

            let secret = Self.trimmed(headerValue)
            let header = Self.trimmed(headerName)
            let field  = header.isEmpty ? "Authorization" : header
            let headers = secret.isEmpty ? [:] : [field: reference(to: secret, field: field)]
            transport = kind == .http ? .http(url: url, headers: headers) : .sse(url: url, headers: headers)
        }
        return (MCPServerConfig(id: id, name: name, transport: transport), secrets)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
#endif
