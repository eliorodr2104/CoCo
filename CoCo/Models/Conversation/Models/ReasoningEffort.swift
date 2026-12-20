import Foundation

/// ReasoningEffort selects how much reasoning budget a model applies to a turn.
nonisolated enum ReasoningEffort: String, Sendable, CaseIterable, Codable, Identifiable {

    case low
    case medium
    case high
    case xhigh
    case max
    case ultra

    var id: String { rawValue }

    var title: String {
        rawValue == "xhigh" ? "XHigh" : rawValue.capitalized
    }

    /// Returns the display label suited to `provider`.
    func title(for provider: ModelProvider) -> String {
        guard provider == .ollama else { return title }

        return self == .low ? "No thinking" : "Thinking"
    }
}
