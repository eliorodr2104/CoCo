import Foundation

/// ModelInfo describes one selectable model exposed by a provider catalogue.
nonisolated struct ModelInfo: Sendable, Hashable, Codable, Identifiable {

    let id           : String
    let title        : String
    let efforts      : [ReasoningEffort]
    let defaultEffort: ReasoningEffort?
    let contextWindow: Int?
    let isDeprecated : Bool

    init(
        id           : String,
        title        : String? = nil,
        efforts      : [ReasoningEffort],
        defaultEffort: ReasoningEffort? = nil,
        contextWindow: Int? = nil,
        isDeprecated : Bool = false
    ) {
        self.id            = id
        self.title         = title ?? Self.displayName(for: id)
        self.efforts       = efforts
        self.defaultEffort = defaultEffort.flatMap { efforts.contains($0) ? $0 : nil }
        self.contextWindow = contextWindow
        self.isDeprecated  = isDeprecated
    }

    /// Compact name for narrow controls, stripping vendor prefixes such as "Google: ".
    var shortTitle: String {
        // By hand, as the composer asks for it at every keystroke: a pattern would be compiled each time.
        let parts = title.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name  = parts.count == 2 && !parts[0].isEmpty && parts[1].first?.isWhitespace == true ? parts[1] : title[...]
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// Effort selected when switching to this model without preserving a prior value.
    var startingEffort: ReasoningEffort {
        defaultEffort ?? (efforts.contains(.medium) ? .medium : efforts.last ?? .medium)
    }

    /// Formats a readable name from a model identifier when a catalogue supplies no title.
    /// An empty one leaves the choice to the provider.
    static func displayName(for id: String) -> String {
        if id.isEmpty { return "Provider default" }

        // A gateway puts the vendor before it, and a snapshot its day after.
        let name   = id.split(separator: "/").last ?? Substring(id)
        let isLong = name.hasSuffix("[1m]")
        let words: [Substring] = (isLong ? name.dropLast(4) : name).split(separator: "-")
        let parts  = words.filter { $0.count != 8 || !$0.allSatisfy(\.isNumber) }
        let ending = isLong ? " 1M" : ""
        switch parts.first ?? "" {
            case "claude" where parts.count >= 3 && parts.dropFirst(2).allSatisfy({ $0.allSatisfy(\.isNumber) }):
                return parts[1].capitalized + " " + parts.dropFirst(2).joined(separator: ".") + ending
            case "gpt" where parts.count >= 2:
                return "GPT-" + parts.dropFirst().map { $0.capitalized }.joined(separator: " ")
            case "gemini" where parts.count >= 2:
                return "Gemini " + parts.dropFirst().map { $0.capitalized }.joined(separator: " ")
            default:
                return id
        }
    }

    /// Who made the model `id` names, for its logo. Nil when the name does not say.
    static func maker(of id: String) -> ModelProvider? {
        let name = (id.split(separator: "/").last ?? "").lowercased()
        let makers: [(ModelProvider, [String])] = [
            (.claudeCode, ["claude", "opus", "sonnet", "haiku", "fable"]),
            (.codex, ["gpt", "codex", "o1", "o3", "o4"]),
            (.gemini, ["gemini"]),
            (.mistral, ["mistral", "devstral", "codestral", "magistral"]),
            (.kimi, ["kimi"]),
        ]
        return makers.first { $0.1.contains(where: name.hasPrefix) }?.0
    }
}
