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

    init(
        toolCallID: String,
        title     : String? = nil,
        kind      : Kind? = nil,
        status    : Status? = nil,
        locations : [String] = []
    ) {
        self.toolCallID = toolCallID
        self.title      = title
        self.kind       = kind
        self.status     = status
        self.locations  = locations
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
            locations : paths
        )
    }
}
