import Foundation

/// What one agent session has used, as far as the agent said. Kept in memory: a session does not outlive the app,
/// and neither does this.
nonisolated struct SessionUsage: Sendable, Hashable {

    /// How full the context was when a turn ended.
    struct Point: Sendable, Hashable, Identifiable {

        let turn        : Int
        let tokens      : Int
        /// The agent compacted its context during the turn.
        let wasCompacted: Bool

        var id: Int { turn }
    }

    /// What there is to say of the context. A share is only given against a size the agent named itself.
    enum Context: Sendable, Hashable {

        /// No turn has ended yet.
        case waiting
        /// Turns ended and the agent said nothing.
        case unreported
        case tokens(Int)
        case share(used: Int, of: Int)

        /// From `0` to `1`, when the size is known.
        var fraction: Double? {
            guard case .share(let used, let size) = self else { return nil }

            return min(max(Double(used) / Double(size), 0), 1)
        }
    }

    let provider: ModelProvider
    /// The model that was asked for last.
    private(set) var model: String?

    private(set) var turns          = 0
    /// Turns whose tokens are known. The counts below cover these alone.
    private(set) var turnsWithTokens = 0
    private(set) var inputTokens    = 0
    private(set) var cachedTokens   = 0
    private(set) var outputTokens   = 0
    private(set) var points         : [Point] = []
    /// Of the whole session, when the agent says.
    private(set) var cost           : AgentCost?

    private var contextTokens: Int?
    private var contextWindow: Int?
    private var hasNewContext = false
    private var hasCompacted  = false

    init(provider: ModelProvider, model: String? = nil) {
        self.provider = provider
        self.model    = model
    }

    var context: Context {
        guard let contextTokens else { return turns == 0 ? .waiting : .unreported }
        guard let contextWindow else { return .tokens(contextTokens) }

        return .share(used: contextTokens, of: contextWindow)
    }

    /// The context as it is for `model`, the one chosen for the next message. What another one said of its size is no
    /// size of this one's.
    func context(for model: String?) -> Context {
        guard model != self.model, case .share(let used, _) = context else { return context }

        return .tokens(used)
    }

    /// A message goes to `model`. The size that was known is another model's, until this one names its own.
    mutating func ask(_ model: String?) {
        if model != self.model { contextWindow = nil }
        self.model = model
    }

    /// The agent said how full its context is, in the middle of a turn or at its end.
    mutating func noteContext(tokens: Int, window: Int?) {
        contextTokens = tokens
        // An agent names the size once and need not repeat it.
        if let window, window > 0 {
            contextWindow = window
        }
        hasNewContext = true
    }

    mutating func noteCost(_ cost: AgentCost) {
        self.cost = cost
    }

    mutating func noteCompaction() {
        hasCompacted = true
    }

    /// A turn ended. One that was stopped has no `usage`, and keeps what was said on its way.
    mutating func finishTurn(_ usage: TurnUsage?) {
        turns += 1
        if let usage {
            if usage.hasTokens {
                turnsWithTokens += 1
                inputTokens     += usage.inputTokens ?? 0
                cachedTokens    += usage.cachedTokens ?? 0
                outputTokens    += usage.outputTokens ?? 0
            }
            if let tokens = usage.contextTokens {
                noteContext(tokens: tokens, window: usage.contextWindow)
            } else if let window = usage.contextWindow, window > 0 {
                contextWindow = window
            }
            hasCompacted = hasCompacted || usage.wasCompacted
            cost         = usage.cost ?? cost
        }
        if hasNewContext, let contextTokens {
            points.append(Point(turn: turns, tokens: contextTokens, wasCompacted: hasCompacted))
        }
        hasNewContext = false
        hasCompacted  = false
    }
}
