import Foundation

/// Something the person should know of the agent's connection, in one line. Whatever it is made of, no secret gets
/// into its words.
nonisolated struct AgentNotice: Sendable, Hashable {

    /// What it is about: a later one of the same in a turn takes its place.
    let key : String
    let text: String

    /// `secrets` are values known to be such, besides all that looks like one.
    private init(
        key           : String,
        text          : String,
        hiding secrets: [String] = []
    ) {
        self.key  = key
        self.text = SecretRedaction.line(text, hiding: secrets)
    }

    static func serverFailed(
        _ name        : String,
        reason        : String?,
        hiding secrets: [String]
    ) -> AgentNotice {
        let reason = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return AgentNotice(
            key   : "mcp-\(name)",
            text  : "MCP server “\(name)” is not available" + (reason.isEmpty ? "" : ": \(reason)"),
            hiding: secrets
        )
    }

    /// `attempt` is the one that begins, out of `limit`, when the agent counts them.
    static func retrying(
        _ reason: String,
        attempt : Int? = nil,
        of limit: Int? = nil
    ) -> AgentNotice {
        let count = attempt.map { attempt in " (\(attempt)" + (limit.map { " of \($0)" } ?? "") + ")" } ?? ""
        return AgentNotice(key: "retry", text: "Trying again\(count): \(reason)")
    }

    static func modelChanged(
        from old: String,
        to new  : String
    ) -> AgentNotice {
        AgentNotice(key: "model", text: "Model changed from \(old) to \(new)")
    }

    static func limitReached(resetsAt date: Date?) -> AgentNotice {
        AgentNotice(
            key : "limit",
            text: "Plan limit reached" + (date.map { ", until \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "")
        )
    }
}
