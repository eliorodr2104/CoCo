#if os(macOS)
import Foundation

/// An MCP server being written or edited. One line says what it is: an address is a remote server,
/// anything else is a command to run on this Mac.
nonisolated struct MCPServerDraft: Sendable, Equatable {

    enum Remote: String, CaseIterable, Identifiable, Sendable {
        case http = "HTTP"
        case sse  = "SSE"

        var id: String { rawValue }
    }

    enum Problem: Error, Equatable, Sendable {
        case endpointMissing
        case endpointInvalid
        case unclosedQuote
        case nameMissing
        case nameTaken(String)
        case secretNameMissing
        case secretNotSaved

        var message: String {
            switch self {
            case .endpointMissing:     "Enter a command or an address."
            case .endpointInvalid:     "Enter a full http:// or https:// address."
            case .unclosedQuote:       "A quote is never closed."
            case .nameMissing:         "Give this server a name."
            case .nameTaken(let name): "A server named “\(name)” already exists."
            case .secretNameMissing:   "Name the environment variable."
            case .secretNotSaved:      "Could not save the secret in the macOS Keychain."
            }
        }
    }

    /// The server to store, and the secret its values refer to, which goes to the Keychain.
    struct Result: Sendable, Equatable {
        var server   : MCPServerConfig
        var secretRef: String?
    }

    private(set) var original: MCPServerConfig?

    var endpoint   = ""
    var name       = ""
    /// `nil` until chosen: the address itself usually tells.
    var remote     : Remote?
    var secretName  = ""
    var secretValue = ""
    /// Environment variables or headers the edited server already has.
    var savedValues: [String: String] = [:]

    init() {}

    init(editing server: MCPServerConfig) {
        original = server
        name     = server.name
        switch server.transport {
        case .stdio(let command, let args, let env):
            endpoint    = ([command] + args).map(Self.quoted).joined(separator: " ")
            savedValues = env
        case .http(let url, let headers):
            endpoint    = url.absoluteString
            remote      = .http
            savedValues = headers
        case .sse(let url, let headers):
            endpoint    = url.absoluteString
            remote      = .sse
            savedValues = headers
        }
    }

    var isEditing: Bool { original != nil }
    var isEmpty: Bool { self == MCPServerDraft() }

    private var trimmedEndpoint: String {
        endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isRemote: Bool {
        trimmedEndpoint.prefix { !$0.isWhitespace }.contains("://")
    }

    var effectiveRemote: Remote {
        remote ?? (URL(string: trimmedEndpoint)?.lastPathComponent.lowercased() == "sse" ? .sse : .http)
    }

    /// What a value is called for this kind of server.
    var secretNamePlaceholder: String {
        isRemote ? "Authorization" : "API_KEY"
    }

    /// Saved values only mean something to the kind of server they were saved for.
    var keepsSavedValues: Bool {
        guard let original else { return false }
        let wasRemote = if case .stdio = original.transport { false } else { true }
        return wasRemote == isRemote
    }

    /// A short name read from the command or the address, used when none is typed.
    var suggestedName: String {
        if isRemote {
            guard let host = URL(string: trimmedEndpoint)?.host() else { return "" }
            let generic: Set<String> = ["mcp", "api", "www"]
            return host
                .split(separator: ".")
                .map(String.init)
                .first { !generic.contains($0) } ?? host
        }
        guard let words = try? Self.words(in: trimmedEndpoint), let command = words.first else { return "" }

        let runners: Set<String> = ["npx", "bunx", "uvx", "pnpm", "yarn", "node", "bun", "deno", "python", "python3", "uv"]
        let verbs  : Set<String> = ["dlx", "run", "exec", "x"]
        let runner = (command as NSString).lastPathComponent
        let subject = runners.contains(runner)
            ? words.dropFirst().first { !$0.hasPrefix("-") && !verbs.contains($0) } ?? runner
            : runner
        return Self.packageName(subject)
    }

    private var effectiveName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? suggestedName : typed
    }

    /// Checks everything that can be checked without touching the Keychain or the disk.
    func result(
        id    : UUID,
        others: [MCPServerConfig]
    ) throws(Problem) -> Result {
        guard !trimmedEndpoint.isEmpty else { throw .endpointMissing }

        var values = keepsSavedValues ? savedValues : [:]
        let secret = secretValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let field  = secretName.trimmingCharacters(in: .whitespacesAndNewlines)
        var secretRef: String?
        if !secret.isEmpty {
            // Remote servers nearly always want this header; variables have no usual name.
            guard isRemote || !field.isEmpty else { throw .secretNameMissing }
            let key = field.isEmpty ? secretNamePlaceholder : field
            let ref = KeychainSecretStore.referenceKey(for: id, field: key)
            values[key] = ref
            secretRef   = ref
        }

        let transport: MCPServerConfig.Transport
        if isRemote {
            guard let url = URL(string: trimmedEndpoint),
                  let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  url.host()?.isEmpty == false else { throw .endpointInvalid }
            transport = switch effectiveRemote {
            case .http: .http(url: url, headers: values)
            case .sse:  .sse(url: url, headers: values)
            }
        } else {
            let words = try Self.words(in: trimmedEndpoint)
            guard let command = words.first, !command.isEmpty else { throw .endpointMissing }
            transport = .stdio(command: command, args: Array(words.dropFirst()), env: values)
        }

        let name = effectiveName
        guard !name.isEmpty else { throw .nameMissing }
        guard !others.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw .nameTaken(name)
        }
        return Result(
            server: MCPServerConfig(
                id       : id,
                name     : name,
                transport: transport,
                isEnabled: original?.isEnabled ?? true
            ),
            secretRef: secretRef
        )
    }

    /// Splits a command line at its spaces, keeping quoted parts together as a shell would.
    static func words(in line: String) throws(Problem) -> [String] {
        var words    : [String] = []
        var current  : String?
        var quote    : Character?
        var isEscaped = false

        for character in line {
            if isEscaped {
                current = (current ?? "") + String(character)
                isEscaped = false
            } else if character == "\\", quote != "'" {
                isEscaped = true
            } else if let open = quote {
                if character == open {
                    quote = nil
                } else {
                    current = (current ?? "") + String(character)
                }
            } else if character == "\"" || character == "'" {
                quote   = character
                current = current ?? ""
            } else if character.isWhitespace {
                if let word = current {
                    words.append(word)
                }
                current = nil
            } else {
                current = (current ?? "") + String(character)
            }
        }
        guard quote == nil else { throw .unclosedQuote }

        if let word = current {
            words.append(word)
        }
        return words
    }

    private static func quoted(_ word: String) -> String {
        let special: (Character) -> Bool = { $0.isWhitespace || "\"'\\".contains($0) }
        guard word.isEmpty || word.contains(where: special) else { return word }

        let escaped = word
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    /// `@modelcontextprotocol/server-filesystem@1.2` is `filesystem`; `@playwright/mcp` is `playwright`.
    private static func packageName(_ package: String) -> String {
        let parts = package.split(separator: "/").map(String.init)
        guard var base = parts.last else { return package }

        if let version = base.dropFirst().firstIndex(of: "@") {
            base = String(base[..<version])
        }
        for affix in ["mcp-server-", "server-", "mcp-"] where base.hasPrefix(affix) && base.count > affix.count {
            base = String(base.dropFirst(affix.count))
            break
        }
        for affix in ["-mcp-server", "-mcp", "-server"] where base.hasSuffix(affix) && base.count > affix.count {
            base = String(base.dropLast(affix.count))
            break
        }
        if ["mcp", "server", "mcp-server"].contains(base), parts.count > 1, let scope = parts.first {
            return scope.trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        }
        return base
    }
}

nonisolated extension MCPServerConfig {

    /// Keychain items this server's variables or headers point to.
    var secretRefs: Set<String> {
        let values = switch transport {
        case .stdio(_, _, let env):                          env.values
        case .http(_, let headers), .sse(_, let headers): headers.values
        }
        return Set(values.filter(KeychainSecretStore.isReference))
    }
}
#endif
