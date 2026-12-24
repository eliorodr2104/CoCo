import Foundation
import Testing
@testable import CoCo

struct SessionUsageTests {

    @Test("The context goes from waiting to tokens, and to a share only once the agent names its size")
    func context() {
        var usage = SessionUsage(provider: .claudeCode)
        #expect(usage.context == .waiting)

        usage.noteContext(tokens: 48_200, window: nil)
        #expect(usage.context == .tokens(48_200) && usage.context.fraction == nil)

        usage.finishTurn(TurnUsage(inputTokens: 10, outputTokens: 5, contextWindow: 200_000))
        #expect(usage.context == .share(used: 48_200, of: 200_000))
        #expect(usage.context.fraction == 0.241)
        #expect(usage.points == [.init(turn: 1, tokens: 48_200, wasCompacted: false)])
    }

    @Test("The size of a context is only that of the model that named it")
    func changesModel() {
        var usage = SessionUsage(provider: .claudeCode)
        usage.ask("big")
        usage.finishTurn(TurnUsage(contextTokens: 50_000, contextWindow: 1_000_000))
        #expect(usage.context(for: "big") == .share(used: 50_000, of: 1_000_000))
        // Chosen for the next message, and nothing asked of it yet.
        #expect(usage.context(for: "small") == .tokens(50_000))

        usage.ask("small")
        #expect(usage.context(for: "small") == .tokens(50_000))
        usage.finishTurn(TurnUsage(contextTokens: 60_000, contextWindow: 200_000))
        usage.ask("small")
        #expect(usage.context == .share(used: 60_000, of: 200_000))
    }

    @Test("An agent that says nothing is told apart from one that has not answered, and a turn without tokens is not counted as one")
    func unreported() {
        var usage = SessionUsage(provider: .mistral)
        usage.finishTurn(TurnUsage())
        usage.finishTurn(nil)
        #expect(usage.context == .unreported)
        #expect(usage.turns == 2 && usage.turnsWithTokens == 0 && usage.points.isEmpty)
    }

    @Test("A compaction marks the turn it happened in, and no other")
    func compaction() {
        var usage = SessionUsage(provider: .claudeCode)
        usage.noteContext(tokens: 190_000, window: 200_000)
        usage.finishTurn(TurnUsage())
        usage.noteCompaction()
        usage.noteContext(tokens: 30_000, window: nil)
        usage.finishTurn(TurnUsage())
        usage.noteContext(tokens: 40_000, window: nil)
        usage.finishTurn(TurnUsage())
        #expect(usage.points.map(\.wasCompacted) == [false, true, false])
        #expect(usage.points.map(\.tokens) == [190_000, 30_000, 40_000])
    }
}
