import Foundation

/// What an agent reported about one turn. A field it did not send stays `nil`: unknown is never zero.
nonisolated struct TurnUsage: Sendable, Hashable {

    /// Tokens read for the first time, cache writes included.
    var inputTokens  : Int?
    /// Tokens served from the prompt cache.
    var cachedTokens : Int?
    var outputTokens : Int?

    /// How full the session's context is, for agents that report only that.
    var contextTokens: Int?
    var contextWindow: Int?

    /// The model that answered, used when the turn did not ask for one.
    var model : String?
    var limits: ProviderLimits?

    var hasTokens: Bool {
        inputTokens != nil || cachedTokens != nil || outputTokens != nil
    }

    init(
        inputTokens  : Int? = nil,
        cachedTokens : Int? = nil,
        outputTokens : Int? = nil,
        contextTokens: Int? = nil,
        contextWindow: Int? = nil,
        model        : String? = nil,
        limits       : ProviderLimits? = nil
    ) {
        self.inputTokens   = inputTokens
        self.cachedTokens  = cachedTokens
        self.outputTokens  = outputTokens
        self.contextTokens = contextTokens
        self.contextWindow = contextWindow
        self.model         = model
        self.limits        = limits
    }

    /// Reads the `result` event of `claude --output-format=stream-json`.
    ///
    /// Its `usage` covers this run alone, also with `--resume`. `modelUsage` and `total_cost_usd`
    /// keep growing with the session, so only the model's name is taken from there.
    init(claudeResult json: JSONValue) {
        let usage   = json["usage"]
        let written = Self.count(usage?["cache_creation_input_tokens"])
        let models  = json["modelUsage"]?.objectValue ?? [:]
        self.init(
            inputTokens : Self.count(usage?["input_tokens"]).map { $0 + (written ?? 0) },
            cachedTokens: Self.count(usage?["cache_read_input_tokens"]),
            outputTokens: Self.count(usage?["output_tokens"]),
            model       : models.count == 1 ? models.keys.first : nil
        )
    }

    /// Reads the `usage` of Codex's `turn.completed`, which counts the whole thread: cached tokens
    /// are part of its input. Subtract the previous total to get one turn.
    init(codexTotal usage: JSONValue?) {
        let input  = Self.count(usage?["input_tokens"])
        let cached = Self.count(usage?["cached_input_tokens"])
        self.init(
            inputTokens : input.map { max(0, $0 - (cached ?? 0)) },
            cachedTokens: cached,
            outputTokens: Self.count(usage?["output_tokens"])
        )
    }

    /// Reads ACP's `usage_update`, which describes the context and not the tokens spent.
    init(acpUpdate json: JSONValue) {
        self.init(
            contextTokens: Self.count(json["used"]),
            contextWindow: Self.count(json["size"])
        )
    }

    /// The part of these running totals that came after `previous`. A total that went backwards says
    /// nothing about the turn, so it becomes unknown.
    func since(_ previous: TurnUsage?) -> TurnUsage {
        guard let previous else { return self }

        func delta(_ path: KeyPath<TurnUsage, Int?>) -> Int? {
            guard let now = self[keyPath: path], let before = previous[keyPath: path], now >= before else {
                return nil
            }
            return now - before
        }
        var turn = self
        turn.inputTokens  = delta(\.inputTokens)
        turn.cachedTokens = delta(\.cachedTokens)
        turn.outputTokens = delta(\.outputTokens)
        return turn
    }

    private static func count(_ value: JSONValue?) -> Int? {
        value?.intValue.flatMap { $0 >= 0 ? $0 : nil }
    }
}
