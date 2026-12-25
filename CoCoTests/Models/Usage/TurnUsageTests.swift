import Foundation
import Testing
@testable import CoCo

struct TurnUsageTests {

    private func json(_ text: String) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    @Test("A resumed Claude turn counts its own tokens, not the session's running totals")
    func claudeResumeCountsOneTurn() throws {
        let usage = TurnUsage(claudeResult: try json("""
        {"type":"result","total_cost_usd":0.0048,
         "usage":{"input_tokens":2,"cache_creation_input_tokens":41,"cache_read_input_tokens":34059,"output_tokens":4},
         "modelUsage":{"claude-haiku-5-5":{"inputTokens":1211,"outputTokens":22,"cacheReadInputTokens":46819}}}
        """))
        #expect(usage.inputTokens == 43)
        #expect(usage.cachedTokens == 34_059)
        #expect(usage.outputTokens == 4)
        #expect(usage.model == "claude-haiku-5-5")
    }

    @Test("Claude's context is all one message read, a subagent's is not the chat's, and its size is taken only when told")
    func claudeContext() throws {
        let usage = #""usage":{"input_tokens":3,"cache_creation_input_tokens":1200,"cache_read_input_tokens":47000,"output_tokens":90}"#
        #expect(TurnUsage(claudeMessage: try json("{\"parent_tool_use_id\":null,\"message\":{\(usage)}}"))?.contextTokens == 48_203)
        #expect(TurnUsage(claudeMessage: try json("{\"parent_tool_use_id\":\"toolu_1\",\"message\":{\(usage)}}")) == nil)
        #expect(TurnUsage(claudeMessage: try json(#"{"message":{}}"#)) == nil)
        let result = TurnUsage(claudeResult: try json(#"{"modelUsage":{"claude-opus-5-5":{"contextWindow":200000}}}"#))
        #expect(result.contextWindow == 200_000 && result.contextTokens == nil)
    }

    @Test("Fields an agent leaves out stay unknown", arguments: [
        #"{"type":"result"}"#,
        #"{"usage":{}}"#,
        #"{"usage":{"input_tokens":"12","output_tokens":-3}}"#,
        #"{"usage":{"input_tokens":1e300,"output_tokens":1.5}}"#,
    ])
    func missingFieldsAreNil(_ text: String) throws {
        let value = try json(text)
        #expect(!TurnUsage(claudeResult: value).hasTokens)
        #expect(!TurnUsage(codexTotal: value["usage"]).hasTokens)
        #expect(TurnUsage(acpUpdate: value).contextTokens == nil)
    }

    @Test("Codex thread totals become one turn")
    func codexTotalsBecomeOneTurn() throws {
        let first  = TurnUsage(codexTotal: try json(#"{"input_tokens":22758,"cached_input_tokens":9472,"output_tokens":5}"#))
        let second = TurnUsage(codexTotal: try json(#"{"input_tokens":46177,"cached_input_tokens":32227,"output_tokens":10}"#))

        #expect(first.since(nil) == first)
        let turn = second.since(first)
        #expect(turn.inputTokens == 664)
        #expect(turn.cachedTokens == 22_755)
        #expect(turn.outputTokens == 5)
        #expect(first.since(second).outputTokens == nil)
    }

    @Test("ACP usage_update fills the context and claims no tokens")
    func acpUpdateIsContextOnly() throws {
        let usage = TurnUsage(acpUpdate: try json(#"{"sessionUpdate":"usage_update","used":53000,"size":200000}"#))
        #expect(usage.contextTokens == 53_000)
        #expect(usage.contextWindow == 200_000)
        #expect(!usage.hasTokens)
    }

    @Test("A cost is the session's: the last one told counts, and one that is no amount is none")
    func costs() throws {
        let acp = TurnUsage(acpUpdate: try json(#"{"used":1,"size":2,"cost":{"amount":0.5,"currency":"EUR"}}"#))
        #expect(acp.cost == AgentCost(amount: 0.5, currency: "EUR"))
        let first = TurnUsage(claudeResult: try json(#"{"total_cost_usd":0.2}"#))
        let later = TurnUsage(claudeResult: try json(#"{"total_cost_usd":0.3}"#))
        #expect(later.after(first).cost?.amount == 0.3)
        #expect(TurnUsage().after(first).cost?.amount == 0.2)
        for text in [#"{}"#, #"{"total_cost_usd":null}"#, #"{"total_cost_usd":-1}"#, #"{"total_cost_usd":"1"}"#] {
            #expect(TurnUsage(claudeResult: try json(text)).cost == nil)
        }

        var session = SessionUsage(provider: .claudeCode)
        session.finishTurn(later)
        session.finishTurn(nil)
        #expect(session.cost?.amount == 0.3)
        #expect(UsageWording.cost(try #require(AgentCost(amount: 0.0002, currency: "USD"))).hasPrefix("<"))
        #expect(UsageWording.cost(try #require(AgentCost(amount: 12.5, currency: "credits"))).hasSuffix(" credits"))
    }

    @Test("Limits told in parts add up, and an old answer does not undo a newer one")
    func mergesLimits() throws {
        func limits(_ windows: String, at time: TimeInterval) throws -> ProviderLimits {
            try #require(ProviderLimits(codexResult: try json("{\"rateLimits\":{\(windows)}}"), readAt: Date(timeIntervalSince1970: time)))
        }
        let both = try limits(#""primary":{"usedPercent":10,"windowDurationMins":300},"secondary":{"usedPercent":20,"windowDurationMins":10080}"#, at: 1)
        let part = try limits(#""primary":{"usedPercent":30,"windowDurationMins":300}"#, at: 2)
        for merged in [part.merged(with: both), both.merged(with: part)] {
            #expect(merged.windows.map(\.used) == [0.3, 0.2] && merged.readAt == part.readAt)
        }
    }

    @Test("Plan limits read both providers' shapes and ignore incomplete windows")
    func planLimits() throws {
        let claude = ProviderLimits(claudeEvent: try json("""
        {"rate_limit_info":{"unifiedWindows":{
          "seven_day":{"utilization":0.23,"resetsAt":1798369200},
          "five_hour":{"utilization":0.11,"resetsAt":1798024200}}}}
        """))
        #expect(claude?.windows.map(\.minutes) == [300, 10_080])
        #expect(claude?.windows.first?.used == 0.11)
        #expect(claude?.windows.first?.resetsAt == Date(timeIntervalSince1970: 1_798_024_200))

        let codex = ProviderLimits(codexResult: try json("""
        {"rateLimits":{"primary":{"usedPercent":3,"windowDurationMins":10080,"resetsAt":1798000000},"secondary":null}}
        """))
        #expect(codex?.windows.count == 1)
        #expect(codex?.windows.first?.used == 0.03)

        #expect(ProviderLimits(claudeEvent: try json(#"{"rate_limit_info":{"status":"allowed"}}"#)) == nil)
        #expect(ProviderLimits(codexResult: try json(#"{"rateLimits":{"primary":{"usedPercent":3}}}"#)) == nil)
    }
}
