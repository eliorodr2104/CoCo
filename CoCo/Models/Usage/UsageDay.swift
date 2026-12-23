import Foundation

/// One day of turns with one model. These counts are all CoCo keeps about usage: no text, title,
/// path or conversation identifier.
nonisolated struct UsageDay: Sendable, Hashable, Codable {

    /// The local calendar day, as `2026-12-23`.
    let day     : String
    let provider: String
    /// `nil` when neither the turn nor the agent named a model.
    let model   : String?

    var turns          : Int = 0
    var failedTurns    : Int = 0
    var seconds        : Double = 0
    /// Turns whose tokens are known. The token counts cover these turns alone.
    var turnsWithTokens: Int = 0
    var inputTokens    : Int?
    var cachedTokens   : Int?
    var outputTokens   : Int?

    init(day: String, provider: ModelProvider, model: String?) {
        self.day      = day
        self.provider = provider.rawValue
        self.model    = model
    }

    mutating func add(_ usage: TurnUsage) {
        guard usage.hasTokens else { return }

        turnsWithTokens += 1
        inputTokens  = Self.sum(inputTokens, usage.inputTokens)
        cachedTokens = Self.sum(cachedTokens, usage.cachedTokens)
        outputTokens = Self.sum(outputTokens, usage.outputTokens)
    }

    private static func sum(_ total: Int?, _ value: Int?) -> Int? {
        guard let value else { return total }

        return (total ?? 0) + value
    }
}
