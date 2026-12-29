import Foundation

/// A server address CoCo agrees to talk to: `https` anywhere, plain `http` only on this Mac.
/// There is no other way to make one, so whoever holds it need not check again.
nonisolated struct CLIProxyEndpoint: Sendable, Hashable {

    enum Problem: LocalizedError, Equatable, Sendable {
        case invalid
        case schemeUnsupported
        case insecureRemote
        case credentialsInURL
        case extraParts

        var errorDescription: String? {
            switch self {
                case .invalid:           "Enter a full address, such as http://127.0.0.1:8317."
                case .schemeUnsupported: "The address must start with http:// or https://."
                case .insecureRemote:    "Plain http:// is only allowed on this Mac. Use https:// for any other server."
                case .credentialsInURL:  "Remove the user name and password from the address. The API key has its own field."
                case .extraParts:        "Remove everything from “?” or “#” on."
            }
        }
    }

    /// Without a trailing slash or `/v1`: `url(for:)` adds what is needed.
    let baseURL: URL
    /// Scheme, host and port, always all three: the server an API key is given to.
    let origin : String

    init(_ text: String) throws(Problem) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let typed = URLComponents(string: text, encodingInvalidCharacters: false),
              let scheme = typed.scheme?.lowercased() else { throw .invalid }

        // `localhost:8317` reads as the scheme “localhost”.
        guard ["http", "https"].contains(scheme) else {
            throw text.contains("://") ? .schemeUnsupported : .invalid
        }
        guard typed.user == nil, typed.password == nil else { throw .credentialsInURL }
        guard typed.query == nil, typed.fragment == nil else { throw .extraParts }
        guard let host = typed.encodedHost?.lowercased(),
              host.wholeMatch(of: /[a-z0-9._-]+|\[[0-9a-f:.]+\]/) != nil,
              typed.port.map((1...65_535).contains) ?? true else { throw .invalid }
        guard scheme == "https" || ["localhost", "127.0.0.1", "[::1]"].contains(host) else { throw .insecureRemote }

        var path = typed.percentEncodedPath[...]
        func dropSlashes() {
            while path.last == "/" { path.removeLast() }
        }
        dropSlashes()
        if path.lowercased().hasSuffix("/management.html") {
            path.removeLast("/management.html".count)
            dropSlashes()
        }
        if path.hasSuffix("/v1") {
            path.removeLast(3)
            dropSlashes()
        }

        // Put together again from the checked parts only.
        var clean = URLComponents()
        clean.scheme             = scheme
        clean.encodedHost        = host
        clean.port               = typed.port
        clean.percentEncodedPath = String(path)
        guard let url = clean.url else { throw .invalid }

        baseURL = url
        origin  = "\(scheme)://\(host):\(typed.port ?? (scheme == "https" ? 443 : 80))"
    }

    /// The address of an OpenAI-compatible call, such as `models` or `chat/completions`.
    func url(for call: String) -> URL {
        baseURL.appending(path: "v1/\(call)")
    }

    /// CLIProxyAPI's unauthenticated liveness endpoint (`/healthz`).
    func healthURL() -> URL {
        baseURL.appending(path: "healthz")
    }

    /// Builds a validated CLIProxyAPI management URL while preserving query items safely.
    func managementURL(
        version   : CLIProxyManagementAPIVersion,
        path      : String,
        queryItems: [URLQueryItem] = []
    ) -> URL {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let url = baseURL.appending(path: "\(version.basePath)/\(trimmed)")
        guard !queryItems.isEmpty,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.queryItems = queryItems
        return components.url ?? url
    }
}
