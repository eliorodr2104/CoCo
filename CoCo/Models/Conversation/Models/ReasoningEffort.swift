import Foundation

/// ReasoningEffort selects how much reasoning budget a model applies to a turn.
///
/// It goes by the agent's own name, so a level CoCo never heard of is shown, saved and sent like any other.
nonisolated struct ReasoningEffort: RawRepresentable, Sendable, Hashable, Codable, Identifiable {

    static let low    = ReasoningEffort(name: "low")
    static let medium = ReasoningEffort(name: "medium")
    static let high   = ReasoningEffort(name: "high")
    static let xhigh  = ReasoningEffort(name: "xhigh")
    static let max    = ReasoningEffort(name: "max")
    static let ultra  = ReasoningEffort(name: "ultra")

    /// The levels to offer where no agent told its own, from the least to the most.
    static let presets: [ReasoningEffort] = [.low, .medium, .high, .xhigh, .max, .ultra]

    let rawValue: String

    /// Nil for a blank name, which no agent takes.
    init?(rawValue: String) {
        guard !rawValue.allSatisfy(\.isWhitespace) else { return nil }

        self.rawValue = rawValue
    }

    private init(name: String) {
        rawValue = name
    }

    var id: String { rawValue }

    var title: String {
        self == .xhigh ? "XHigh" : rawValue.replacing(/[_-]+/, with: " ").capitalized
    }

    /// Returns the display label suited to `provider`.
    func title(for provider: ModelProvider) -> String {
        guard provider == .ollama else { return title }

        return self == .low ? "No thinking" : "Thinking"
    }
}
