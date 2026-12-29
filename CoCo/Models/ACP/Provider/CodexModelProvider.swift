import Foundation

/// The server Codex asks instead of OpenAI's, as one of its `model_providers`. It never holds the key, only the name
/// of the environment variable the key is in.
nonisolated struct CodexModelProvider: Sendable, Hashable, Codable {

    /// CoCo's own name: Codex merges this entry with one of the same name in the person's `config.toml`, whose
    /// `http_headers` would then go to this server.
    static let id          = "coco_proxy"
    static let keyVariable = "COCO_PROXY_API_KEY"

    let name   : String
    let baseURL: URL
    /// Nil for a server that asks for no key: Codex refuses to start a turn when the variable is not there.
    let envKey : String?

    var json: JSONValue {
        var fields: [String: JSONValue] = [
            "name"    : .string(name),
            "base_url": .string(baseURL.absoluteString),
            "wire_api": .string("responses"),
        ]
        fields["env_key"] = envKey.map(JSONValue.string)
        return .object(fields)
    }
}
