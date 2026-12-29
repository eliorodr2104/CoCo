#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct CLIProxyPooledLimitsTests {

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func makeAccount(
        id         : String,
        provider   : String = "codex",
        displayName: String? = nil,
        email      : String? = nil,
        health     : CLIProxyAccountHealth = .healthy,
        windows    : [CLIProxyQuotaWindow]
    ) -> CLIProxyAccountLimits {
        CLIProxyAccountLimits(
            id            : id,
            authIndex     : id,
            providerKey   : provider,
            displayName   : displayName ?? id,
            email         : email,
            plan          : "Plus",
            workspaceID   : nil,
            health        : health,
            routedModels  : nil,
            windows       : windows,
            metrics       : [],
            availability  : .available,
            checkedAt     : now,
            lastGoodAt    : now,
            nextRetryAfter: nil,
            successCount  : 10,
            failedCount   : 0,
            isStaleReading: false
        )
    }

    @Test("Matches T3 Code pooled Session and Weekly averages and replenishment deltas")
    func matchesPooledMath() throws {
        let sessionResets = [
            now.addingTimeInterval(2 * 3_600 + 28 * 60),
            now.addingTimeInterval(3 * 3_600 + 21 * 60),
            now.addingTimeInterval(4 * 3_600 + 59 * 60),
            now.addingTimeInterval(4 * 3_600 + 59 * 60),
            now.addingTimeInterval(4 * 3_600 + 59 * 60),
            now.addingTimeInterval(4 * 3_600 + 59 * 60),
        ]
        let sessionRemaining = [0.86, 1.0, 1.0, 1.0, 1.0, 1.0]
        let weeklyResets = [
            now.addingTimeInterval(6 * 86_400 + 21 * 3_600),
            now.addingTimeInterval(6 * 86_400 + 16 * 3_600),
            now.addingTimeInterval(6 * 86_400 + 23 * 3_600),
            now.addingTimeInterval(6 * 86_400 + 23 * 3_600),
            now.addingTimeInterval(6 * 86_400 + 23 * 3_600),
            now.addingTimeInterval(6 * 86_400 + 23 * 3_600),
        ]
        let weeklyRemaining = [0.98, 0.94, 1.0, 1.0, 1.0, 1.0]

        let accounts = (0..<6).map { idx in
            makeAccount(
                id         : "acct-\(idx)",
                displayName: "user-\(idx)",
                email      : "u.p\(idx)@example.com",
                windows    : [
                    CLIProxyQuotaWindow(id: "5h", kind: .fiveHour, label: "5-hour", remainingFraction: sessionRemaining[idx], resetsAt: sessionResets[idx]),
                    CLIProxyQuotaWindow(id: "7d", kind: .weekly, label: "Weekly", remainingFraction: weeklyRemaining[idx], resetsAt: weeklyResets[idx]),
                ]
            )
        }

        let groups = CLIProxyPooledLimits.build(from: accounts, at: now)
        #expect(groups.count == 1)
        let codex = try #require(groups.first)
        #expect(codex.title == "Codex")
        #expect(codex.modelProvider == .codex)
        #expect(codex.windows.count == 2)

        let session = codex.windows[0]
        #expect(session.title == "Session")
        #expect((session.remainingFraction * 100).rounded() == 98)
        let sessionDelta = try #require(session.nextRecoveryDeltaFraction)
        #expect((sessionDelta * 100).rounded() == 2)
        let sessionAt = try #require(session.nextRecoveryAt)
        #expect(CLIProxyPooledLimits.compactCountdown(until: sessionAt, from: now) == "2h 28m")

        let weekly = codex.windows[1]
        #expect(weekly.title == "Weekly")
        #expect((weekly.remainingFraction * 100).rounded() == 99)
        let weeklyDelta = try #require(weekly.nextRecoveryDeltaFraction)
        #expect((weeklyDelta * 100).rounded() == 1)
        let weeklyAt = try #require(weekly.nextRecoveryAt)
        #expect(CLIProxyPooledLimits.compactCountdown(until: weeklyAt, from: now) == "6d 16h")

        // Account ordering stays aligned across Session and Weekly.
        #expect(session.slots.map(\.accountID) == weekly.slots.map(\.accountID))
    }

    @Test("Separates providers, excludes disabled accounts, and omits missing/full recoveries")
    func multiProviderAndRecoveryRules() throws {
        let soon = now.addingTimeInterval(1_800)
        let accounts: [CLIProxyAccountLimits] = [
            makeAccount(id: "codex-a", provider: "codex", windows: [
                CLIProxyQuotaWindow(id: "5h", kind: .fiveHour, label: "5-hour", remainingFraction: 0.6, resetsAt: soon),
            ]),
            makeAccount(id: "codex-b", provider: "codex", windows: [
                CLIProxyQuotaWindow(id: "5h", kind: .fiveHour, label: "5-hour", remainingFraction: 0.8, resetsAt: soon.addingTimeInterval(30)),
            ]),
            makeAccount(id: "codex-off", provider: "codex", health: .disabled, windows: [
                CLIProxyQuotaWindow(id: "5h", kind: .fiveHour, label: "5-hour", remainingFraction: 0.0, resetsAt: soon),
            ]),
            makeAccount(id: "claude-full", provider: "claude", windows: [
                CLIProxyQuotaWindow(id: "5h", kind: .fiveHour, label: "5-hour", remainingFraction: 1.0, resetsAt: soon),
            ]),
            makeAccount(id: "claude-no-reset", provider: "claude", windows: [
                CLIProxyQuotaWindow(id: "7d", kind: .weekly, label: "Weekly", remainingFraction: 0.5, resetsAt: nil),
            ]),
        ]

        let groups = CLIProxyPooledLimits.build(from: accounts, at: now)
        #expect(groups.map(\.providerKey) == ["codex", "claude"])

        // Codex excludes disabled account and batches both accounts resetting within 60s.
        let codexSession = try #require(groups[0].windows.first)
        #expect(codexSession.slots.count == 2)
        #expect(abs(codexSession.remainingFraction - 0.7) < 0.0001)
        let combinedDelta = try #require(codexSession.nextRecoveryDeltaFraction)
        #expect(abs(combinedDelta - 0.3) < 0.0001)

        // Full bucket (1.0) and missing resetsAt never fabricate a recovery delta.
        #expect(groups[1].windows[0].nextRecoveryDeltaFraction == nil)
        #expect(groups[1].windows[0].nextRecoveryAt == nil)
        #expect(groups[1].windows[1].nextRecoveryDeltaFraction == nil)
        #expect(groups[1].windows[1].nextRecoveryAt == nil)
    }

    @Test("Extracts clean initials, stable FNV-1a color indices, and compact countdowns")
    func helpers() {
        #expect(CLIProxyPooledLimits.initials(from: "primary", email: "k.cat@example.com") == "KC")
        #expect(CLIProxyPooledLimits.initials(from: "Jane Hopper", email: nil) == "JH")
        #expect(CLIProxyPooledLimits.initials(from: "alice", email: nil) == "AL")
        #expect(CLIProxyPooledLimits.initials(from: "---", email: nil) == "??")

        let first = CLIProxyPooledLimits.deterministicColorIndex(for: "acct-42")
        let second = CLIProxyPooledLimits.deterministicColorIndex(for: "acct-42")
        #expect(first == second)
        #expect((0..<6).contains(first))

        #expect(CLIProxyPooledLimits.compactCountdown(until: now.addingTimeInterval(30), from: now) == "<1m")
        #expect(CLIProxyPooledLimits.compactCountdown(until: now.addingTimeInterval(45 * 60), from: now) == "45m")
        #expect(CLIProxyPooledLimits.compactCountdown(until: now.addingTimeInterval(2 * 3_600 + 15 * 60), from: now) == "2h 15m")
        #expect(CLIProxyPooledLimits.compactCountdown(until: now.addingTimeInterval(6 * 86_400 + 16 * 3_600), from: now) == "6d 16h")
    }
}
#endif
