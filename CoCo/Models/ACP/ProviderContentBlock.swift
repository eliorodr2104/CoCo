import Foundation

/// Structured content block carried in `session/prompt` requests and `session/update` chunks.
nonisolated enum ProviderContentBlock: Sendable, Hashable {

    case text(String)
    case image(base64Data: String, mimeType: String)
    case resourceLink(uri: String, name: String, mimeType: String?)
    case resource(uri: String, name: String, mimeType: String, contents: Contents)

    /// A file's own contents, as text or in Base64.
    enum Contents: Sendable, Hashable {

        case text(String)
        case blob(String)
    }

    /// The block in words, for a tool that takes nothing but text. A link says it is only that, so the agent
    /// does not answer as if it had read the file. `nil` for what has no words.
    var plainText: String? {
        switch self {
        case .text(let text):
            text
        case .resource(let uri, let name, _, .text(let text)):
            "<attached_file name=\"\(name)\" path=\"\(Self.path(uri))\">\n\(text)\n</attached_file>"
        case .resourceLink(let uri, let name, _):
            "[Attached: \(name). Its contents are not included here; open it at \(Self.path(uri))]"
        case .image, .resource:
            nil
        }
    }

    static func path(_ uri: String) -> String {
        URL(string: uri)?.path(percentEncoded: false) ?? uri
    }

    func jsonValue() -> JSONValue {
        switch self {
        case .text(let text):
            return .object([
                "type": .string("text"),
                "text": .string(text),
            ])
        case .image(let base64Data, let mimeType):
            return .object([
                "type"    : .string("image"),
                "data"    : .string(base64Data),
                "mimeType": .string(mimeType),
            ])
        case .resourceLink(let uri, let name, let mimeType):
            var dict: [String: JSONValue] = [
                "type": .string("resource_link"),
                "uri" : .string(uri),
                "name": .string(name),
            ]
            if let mimeType {
                dict["mimeType"] = .string(mimeType)
            }
            return .object(dict)
        case .resource(let uri, _, let mimeType, let contents):
            var resource: [String: JSONValue] = [
                "uri"     : .string(uri),
                "mimeType": .string(mimeType),
            ]
            switch contents {
            case .text(let text): resource["text"] = .string(text)
            case .blob(let data): resource["blob"] = .string(data)
            }
            return .object([
                "type"    : .string("resource"),
                "resource": .object(resource),
            ])
        }
    }
}
