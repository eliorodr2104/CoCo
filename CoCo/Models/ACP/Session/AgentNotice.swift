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
        // Hidden before the words are made fewer, and again in the whole line.
        let reason = reason.map { SecretRedaction.line($0, hiding: secrets) }
        return AgentNotice(key: "mcp-\(name)", text: NoticeLine.serverFailed(name, reason: reason), hiding: secrets)
    }

    /// `attempt` is the one that begins, out of `limit`, when the agent counts them.
    static func retrying(
        _ reason: String,
        attempt : Int? = nil,
        of limit: Int? = nil
    ) -> AgentNotice {
        AgentNotice(key: "retry", text: NoticeLine.retrying(SecretRedaction.line(reason), attempt: attempt, of: limit))
    }

    /// It keeps the models' own names, which `NoticeLine` shows by their titles and logos.
    static func modelChanged(
        from old: String,
        to new  : String
    ) -> AgentNotice {
        AgentNotice(key: "model", text: "Model changed from \(old) to \(new)")
    }

    /// The day is said only when it is another one.
    static func limitReached(
        resetsAt date: Date?,
        now          : Date = .now
    ) -> AgentNotice {
        let until = date.map { date in
            date.formatted(date: Calendar.current.isDate(date, inSameDayAs: now) ? .omitted : .abbreviated, time: .shortened)
        }
        return AgentNotice(key: "limit", text: NoticeLine.limitReached(until: until))
    }
}
