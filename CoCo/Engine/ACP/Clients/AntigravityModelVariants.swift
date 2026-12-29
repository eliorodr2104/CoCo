import Foundation

/// The levels of effort each of Antigravity's models takes, by the list it keeps for older clients.
///
/// Its effort option only has those of the model in use. The older list has every model once for each level it takes, as
/// `gemini-4-carbon-low` and `gemini-4-carbon-high`, and is the one place that tells them all.
nonisolated struct AntigravityModelVariants: Sendable, Hashable {

    private let ids: Set<String>

    /// `models` is what the agent answers under that name. Nil when it lists none.
    init?(_ models: JSONValue?) {
        let listed = models?["availableModels"]?.arrayValue ?? []
        ids = Set(listed.compactMap { $0["modelId"]?.stringValue })
        if ids.isEmpty { return nil }
    }

    /// Only by the names of levels: `gemini-pro-orchestrator-neon` is a model beside `gemini-pro-orchestrator`, not a
    /// level of it.
    func efforts(of modelID: String) -> [ReasoningEffort] {
        ReasoningEffort.presets.filter { ids.contains("\(modelID)-\($0.rawValue)") }
    }
}
