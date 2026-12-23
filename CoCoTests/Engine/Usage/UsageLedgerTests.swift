import Foundation
import Testing
@testable import CoCo

struct UsageLedgerTests {

    private func withFile(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("coco-usage-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder.appendingPathComponent("usage.json"))
    }

    @Test("Adds up one day per provider and model, and reads it back")
    func aggregatesAndPersists() async throws {
        try await withFile { url in
            let ledger = UsageLedger(fileURL: url)
            let noon   = Date(timeIntervalSince1970: 1_798_023_600)
            let known  = TurnUsage(inputTokens: 10, outputTokens: 4)

            try await ledger.record(provider: .codex, model: "a", seconds: 2, failed: false, usage: known, at: noon)
            try await ledger.record(provider: .codex, model: "a", seconds: 3, failed: true, usage: nil, at: noon)
            try await ledger.record(provider: .codex, model: "b", seconds: 1, failed: false, usage: nil, at: noon)
            try await ledger.record(
                provider: .codex, model: "a", seconds: 1, failed: false, usage: nil, at: noon + 86_400
            )

            let days = await UsageLedger(fileURL: url).days()
            #expect(days.count == 3)
            let first = try #require(days.first)
            #expect(first.day == UsageLedger.day(of: noon))
            #expect(first.turns == 2)
            #expect(first.failedTurns == 1)
            #expect(first.seconds == 5)
            #expect(first.turnsWithTokens == 1)
            #expect(first.inputTokens == 10)
            #expect(first.cachedTokens == nil)
            #expect(days[1].outputTokens == nil)
        }
    }

    @Test("The file holds counts, a day, a provider and a model, and nothing else")
    func fileHoldsOnlyCounts() async throws {
        try await withFile { url in
            let ledger = UsageLedger(fileURL: url)
            let limits = try #require(ProviderLimits(codexResult: .object([
                "rateLimits": .object(["primary": .object([
                    "usedPercent": .number(3), "windowDurationMins": .number(300),
                ])]),
            ])))
            let usage = TurnUsage(
                inputTokens: 1, cachedTokens: 1, outputTokens: 1, contextTokens: 9, model: "x", limits: limits
            )
            try await ledger.record(provider: .claudeCode, model: "m", seconds: 1, failed: false, usage: usage)

            let rows = try JSONDecoder().decode([[String: JSONValue]].self, from: Data(contentsOf: url))
            #expect(rows.count == 1)
            #expect(Set(rows[0].keys) == [
                "day", "provider", "model", "turns", "failedTurns", "seconds",
                "turnsWithTokens", "inputTokens", "cachedTokens", "outputTokens",
            ])
        }
    }

    @Test("Clearing removes the file and later turns start again from zero")
    func clearStartsOver() async throws {
        try await withFile { url in
            let ledger = UsageLedger(fileURL: url)
            try await ledger.clear()
            try await ledger.record(provider: .codex, model: nil, seconds: 1, failed: false, usage: nil)
            #expect(FileManager.default.fileExists(atPath: url.path))

            try await ledger.clear()
            #expect(!FileManager.default.fileExists(atPath: url.path))
            #expect(await ledger.days().isEmpty)

            try await ledger.record(provider: .codex, model: nil, seconds: 1, failed: false, usage: nil)
            #expect(await UsageLedger(fileURL: url).days().first?.turns == 1)
        }
    }

    @Test("A day follows the local calendar")
    func dayIsLocal() throws {
        let instant = Date(timeIntervalSince1970: 1_798_068_600) // 2026-12-23 23:30 UTC
        #expect(UsageLedger.day(of: instant, in: try #require(TimeZone(identifier: "UTC"))) == "2026-12-23")
        #expect(UsageLedger.day(of: instant, in: try #require(TimeZone(identifier: "Europe/Rome"))) == "2026-12-24")
    }
}
