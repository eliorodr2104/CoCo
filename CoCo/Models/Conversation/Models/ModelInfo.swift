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
        let stripped = title.replacing(
            /^[^:]+:\s+/,
            with: ""
        )
        return stripped.trimmingCharacters(in: .whitespaces)
    }

    /// Effort selected when switching to this model without preserving a prior value.
    var startingEffort: ReasoningEffort {
        defaultEffort ?? (efforts.contains(.medium) ? .medium : efforts.last ?? .medium)
    }

    /// Formats a readable name from a model identifier when a catalogue supplies no title.
    /// An empty one leaves the choice to the provider.
    static func displayName(for id: String) -> String {
        if id.isEmpty { return "Provider default" }

        let parts = id.split(separator: "-")
        switch parts.first ?? "" {
            case "claude" where parts.count >= 3 && parts.dropFirst(2).allSatisfy({ $0.allSatisfy(\.isNumber) }):
                return parts[1].capitalized + " " + parts.dropFirst(2).joined(separator: ".")
            case "gpt" where parts.count >= 2:
                return "GPT-" + parts.dropFirst().map { $0.capitalized }.joined(separator: "-")
            case "gemini" where parts.count >= 2:
                return "Gemini " + parts.dropFirst().map { $0.capitalized }.joined(separator: " ")
            default:
                return id
        }
    }
}
