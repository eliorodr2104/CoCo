import Foundation

/// What a notice says in the chat: a few words, and what they are about. It is read from the line the chat keeps, also
/// from one that was written in the longer words of before.
nonisolated struct NoticeLine: Sendable, Hashable {

    enum Subject: Sendable, Hashable {
        case retry
        case server
        case limit
        /// The models' own names, as the agent says them.
        case model(from: String, to: String)
        case other
    }

    let subject: Subject
    let text   : String

    init(_ saved: String) {
        if let match = saved.wholeMatch(of: /Model changed from (.+?) to (.+)/) {
            let (old, new) = (String(match.1), String(match.2))
            subject = .model(from: old, to: new)
            text    = "\(ModelInfo.displayName(for: old)) → \(ModelInfo.displayName(for: new))"
        } else if let match = saved.wholeMatch(of: /Trying again(?: \((\d+)(?: of (\d+))?\))?: (.*)/) {
            subject = .retry
            text    = Self.retrying(String(match.3), attempt: match.1.flatMap { Int($0) }, of: match.2.flatMap { Int($0) })
        } else if let match = saved.wholeMatch(of: /MCP server “(.+?)” is not available(?:: (.*))?/) {
            subject = .server
            text    = Self.serverFailed(String(match.1), reason: match.2.map(String.init))
        } else if let match = saved.wholeMatch(of: /Plan limit reached(?:, until (.+))?/) {
            subject = .limit
            text    = Self.limitReached(until: match.1.map(String.init))
        } else {
            subject = saved.hasPrefix("Retrying") ? .retry : saved.hasPrefix("MCP “") ? .server : saved.hasPrefix("Plan limit") ? .limit : .other
            text    = saved
        }
    }

    /// The same for someone who does not see it.
    var spoken: String {
        guard case .model(let old, let new) = subject else { return text }

        return "Model changed from \(ModelInfo.displayName(for: old)) to \(ModelInfo.displayName(for: new))"
    }

    var symbolName: String? {
        switch subject {
        case .retry:         "arrow.clockwise"
        case .server:        "exclamationmark.triangle"
        case .limit:         "clock"
        case .model, .other: nil
        }
    }

    // MARK: Words

    /// Their reasons have to be free of secrets already: what makes one recognizable can be lost in fewer words.
    static func retrying(
        _ reason: String,
        attempt : Int?,
        of limit: Int?
    ) -> String {
        // Codex counts in its own words: "Reconnecting... 1/5".
        if attempt == nil, let match = reason.wholeMatch(of: /(.*?)[.…\s]*\b(\d+)\/(\d+)/) {
            return retrying(String(match.1), attempt: Int(match.2), of: Int(match.3))
        }
        let count = attempt.map { attempt in " \(attempt)" + (limit.map { "/\($0)" } ?? "") } ?? ""
        return joined("Retrying\(count)", brief(reason))
    }

    static func serverFailed(_ name: String, reason: String?) -> String {
        joined("MCP “\(name)” unavailable", brief(reason ?? ""))
    }

    static func limitReached(until date: String?) -> String {
        date.map { "Plan limit · Resets \($0)" } ?? "Plan limit reached"
    }

    private static func joined(_ start: String, _ reason: String) -> String {
        reason.isEmpty ? start : "\(start) · \(reason)"
    }

    /// "the service is overloaded (529)" is "Overloaded".
    private static func brief(_ reason: String) -> String {
        let words = reason
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacing(/^the (?:model|service|server) is\s/, with: "")
            .replacing(/(?: \(\d{3}\))?\.?$/, with: "")
        // Only a word: a path or an address starts as it is written.
        guard words.prefixMatch(of: /[a-z]+(?:\s|$)/) != nil else { return words }

        return words.prefix(1).uppercased() + words.dropFirst()
    }
}
