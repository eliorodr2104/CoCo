import Foundation

/// Structured content block carried in `session/prompt` requests and `session/update` chunks.
nonisolated enum ACPContentBlock: Sendable, Hashable {

    case text(String)
    case image(base64Data: String, mimeType: String)
    case resourceLink(uri: String, name: String, mimeType: String?)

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
        }
    }
}
