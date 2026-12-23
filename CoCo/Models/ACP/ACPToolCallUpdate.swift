import Foundation

/// Snapshot or incremental update describing one tool call emitted by an ACP agent.
nonisolated struct ACPToolCallUpdate: Sendable, Hashable {

    enum Kind: String, Sendable, Hashable, Codable {
        case read
        case edit
        case delete
        case move
        case search
        case execute
        case think
        case fetch
        case other
    }

    enum Status: String, Sendable, Hashable, Codable {
        case pending
        case inProgress = "in_progress"
        case completed
        case failed
    }

    let toolCallID: String
    let title     : String?
    let kind      : Kind?
    let status    : Status?
    let locations : [String]
    /// What the tool printed, and how its command ended, when the agent says.
    let output    : String?
    let exitCode  : Int?

    init(
        toolCallID: String,
        title     : String? = nil,
        kind      : Kind? = nil,
        status    : Status? = nil,
        locations : [String] = [],
        output    : String? = nil,
        exitCode  : Int? = nil
    ) {
        self.toolCallID = toolCallID
        self.title      = title
        self.kind       = kind
        self.status     = status
        self.locations  = locations
        self.output     = output
        self.exitCode   = exitCode
    }

    init?(json: JSONValue) {
        guard let id = json["toolCallId"]?.stringValue else { return nil }

        let kind   = json["kind"]?.stringValue.flatMap(Kind.init(rawValue:))
        let status = json["status"]?.stringValue.flatMap(Status.init(rawValue:))
        let paths  = json["locations"]?.arrayValue?.compactMap { entry in
            entry["path"]?.stringValue
        } ?? []
        self.init(
            toolCallID: id,
            title     : json["title"]?.stringValue,
            kind      : kind,
            status    : status,
            locations : paths,
            output    : Self.text(of: json["rawOutput"]) ?? Self.text(of: json["content"]),
            exitCode  : json["rawOutput"]?["exit_code"]?.intValue ?? json["rawOutput"]?["exitCode"]?.intValue
        )
    }

    /// The words in a tool's result, which agents write as a string, as a list of blocks or under a name.
    static func text(of result: JSONValue?) -> String? {
        let text: String? = switch result {
        case .string(let text):
            text
        case .array(let blocks):
            blocks.compactMap { block in
                block["text"]?.stringValue ?? block["content"]?["text"]?.stringValue
            }
            .joined(separator: "\n")
        case .object(let fields):
            ["formatted_output", "aggregated_output", "output"].lazy.compactMap { Self.text(of: fields[$0]) }.first
                ?? [fields["stdout"], fields["stderr"]].compactMap { Self.text(of: $0) }.joined(separator: "\n")
        default:
            nil
        }
        return text.flatMap { $0.isEmpty ? nil : $0 }
    }
}
