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
    /// The agent compacted its context during the turn.
    var wasCompacted = false

    /// The model that answered, used when the turn did not ask for one.
    var model : String?
    var limits: ProviderLimits?
    /// What the whole session has cost by now, not this turn alone.
    var cost  : AgentCost?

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
        limits       : ProviderLimits? = nil,
        cost         : AgentCost? = nil
    ) {
        self.inputTokens   = inputTokens
        self.cachedTokens  = cachedTokens
        self.outputTokens  = outputTokens
        self.contextTokens = contextTokens
        self.contextWindow = contextWindow
        self.model         = model
        self.limits        = limits
        self.cost          = cost
    }

    /// Reads the `result` event of `claude --output-format=stream-json`.
    ///
    /// Its `usage` covers this run alone, also with `--resume`. `modelUsage` and `total_cost_usd`
    /// keep growing with the session, so only the model's name, the size of its context when it says one, and the
    /// session's cost are taken from there.
    init(claudeResult json: JSONValue) {
        let usage   = json["usage"]
        let written = Self.count(usage?["cache_creation_input_tokens"])
        let models  = json["modelUsage"]?.objectValue ?? [:]
        self.init(
            inputTokens : Self.count(usage?["input_tokens"]).map { $0 + (written ?? 0) },
            cachedTokens: Self.count(usage?["cache_read_input_tokens"]),
            outputTokens: Self.count(usage?["output_tokens"]),
            contextWindow: models.count == 1 ? Self.count(models.values.first?["contextWindow"]) : nil,
            model       : models.count == 1 ? models.keys.first : nil,
            cost        : AgentCost(amount: json["total_cost_usd"]?.doubleValue, currency: "USD")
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

    /// Reads ACP's `usage_update`, which describes the context and the session's cost, and not the tokens spent.
    init(acpUpdate json: JSONValue) {
        self.init(
            contextTokens: Self.count(json["used"]),
            contextWindow: Self.count(json["size"]),
            cost         : AgentCost(amount: json["cost"]?["amount"]?.doubleValue, currency: json["cost"]?["currency"]?.stringValue)
        )
    }

    /// Takes the tokens of a whole turn from the answer to ACP's `session/prompt`.
    mutating func takeTokens(acpUsage json: JSONValue) {
        inputTokens  = Self.count(json["inputTokens"]).map { $0 + (Self.count(json["cachedWriteTokens"]) ?? 0) }
        cachedTokens = Self.count(json["cachedReadTokens"])
        outputTokens = Self.count(json["outputTokens"])
    }

    /// Reads how full Claude's context is from one message of `claude --output-format=stream-json`: all that was
    /// read to write it. The `result` adds up every message of the turn, which says nothing about the context.
    ///
    /// Nil for a subagent's message, which has a context of its own.
    init?(claudeMessage json: JSONValue) {
        guard json["parent_tool_use_id"]?.stringValue == nil,
              let usage = json["message"]?["usage"],
              let input = Self.count(usage["input_tokens"]) else { return nil }

        let cached = Self.count(usage["cache_read_input_tokens"]) ?? 0
        let tokens = input + cached + (Self.count(usage["cache_creation_input_tokens"]) ?? 0)
        guard tokens > 0 else { return nil }

        self.init(contextTokens: tokens)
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

    /// This and what the same turn had spent before.
    func after(_ earlier: TurnUsage?) -> TurnUsage {
        guard let earlier else { return self }

        func sum(_ path: KeyPath<TurnUsage, Int?>) -> Int? {
            guard let now = self[keyPath: path], let before = earlier[keyPath: path] else { return nil }

            return now + before
        }
        var turn = self
        turn.inputTokens  = sum(\.inputTokens)
        turn.cachedTokens = sum(\.cachedTokens)
        turn.outputTokens = sum(\.outputTokens)
        turn.cost         = cost ?? earlier.cost
        return turn
    }

    private static func count(_ value: JSONValue?) -> Int? {
        value?.intValue.flatMap { $0 >= 0 ? $0 : nil }
    }
}
