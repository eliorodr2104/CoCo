import Foundation
import Testing
@testable import CoCo

@Suite("Pooled limits, as they are shown")
struct PoolGroupTests {

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func window(
        _ kind : CLIProxyQuotaWindow.WindowKind,
        _ left : Double?,
        resets : TimeInterval? = 3_600,
        label  : String = "Label"
    ) -> CLIProxyQuotaWindow {
        CLIProxyQuotaWindow(
            id               : "\(kind)-\(label)",
            kind             : kind,
            label            : label,
            remainingFraction: left,
            resetsAt         : resets.map { now.addingTimeInterval($0) }
        )
    }

    private func account(
        _ id    : String,
        provider: String = "codex",
        health  : CLIProxyAccountHealth = .healthy,
        isStale : Bool = false,
        _ windows: [CLIProxyQuotaWindow] = []
    ) -> CLIProxyAccountLimits {
        .sample(id, provider: provider, health: health, readAt: now.addingTimeInterval(isStale ? -600 : 0), isStale: isStale, windows)
    }

    private func group(_ accounts: CLIProxyAccountLimits...) throws -> PoolGroup {
        try #require(PoolGroup.groups(of: accounts, at: now).first)
    }

    // MARK: - Accounts of a provider

    @Test("Without an account there is nothing, and one that is off is left out")
    func none() {
        #expect(PoolGroup.groups(of: [], at: now).isEmpty)
        #expect(PoolGroup.groups(of: [account("a", health: .disabled)], at: now).isEmpty)
    }

    @Test("One account is the whole bar")
    func single() throws {
        let group = try group(account("a", [window(.weekly, 0.72)]))
        #expect(group.title == "Codex" && group.provider == .codex)
        #expect(group.windows.map(\.title) == ["Weekly"])
        #expect(group.windows.first?.segments.map(\.fill) == [0.72])
        #expect(group.whole.fill == 0.72 && group.whole.condition == .open)
        #expect(group.summary == "72% left")
        #expect(group.words == "Weekly limit, 72% left, 1 account")
        #expect(group.health == .good)
    }

    @Test("Every limit has a part for each account, in one order, whatever they tell")
    func uneven() throws {
        let group = try group(
            account("a", [window(.fiveHour, 1), window(.weekly, 0.4)]),
            account("b", [window(.fiveHour, 0), window(.weekly, 0.2)]),
            account("c", [window(.weekly, nil)])
        )
        #expect(group.windows.map(\.title) == ["Session", "Weekly"])
        for window in group.windows {
            #expect(window.segments.map(\.id) == ["a", "b", "c"])
        }
        #expect(group.windows[0].segments.map(\.condition) == [.open, .spent, .unknown])
        #expect(group.windows[1].segments.map(\.condition) == [.open, .open, .unknown])
        // Who tells nothing does not count as having nothing.
        #expect(group.windows[0].left == 0.5)
        #expect(abs(group.windows[1].left - 0.3) < 0.0001)
        // Closed, it tells the limit that is reached first.
        #expect(group.tightest?.title == "Weekly")
        #expect(group.summary == "30% left")
        #expect(group.accounts.map(\.condition) == [.open, .spent, .unknown])
        #expect(group.health == .mixed)
    }

    @Test("Providers come in the usual order, and one CoCo does not know is still shown")
    func providers() {
        let groups = PoolGroup.groups(of: [account("x", provider: "somebody"), account("l", provider: "claude"), account("c")], at: now)
        #expect(groups.map(\.id) == ["codex", "claude", "somebody"])
        #expect(groups.last?.provider == nil)
        #expect(groups.last?.summary == "No quota data")
        #expect(groups.last?.health == .unknown)
        #expect(groups.last?.accounts.map(\.label) == ["x"])
        #expect(groups.last?.whole.condition == .unknown)
    }

    // MARK: - An account

    @Test("Under each part is the name of its account, what it has left of that limit, and when it starts again")
    func captions() throws {
        let group = try group(
            account("ana", [window(.fiveHour, 0.9), window(.weekly, 0.34, resets: 86_400)]),
            account("ops", [window(.fiveHour, 0), window(.weekly, 0.2, resets: nil)])
        )
        #expect(group.windows[0].segments.map(\.label) == ["ana", "ops"])
        #expect(group.windows[0].segments.map(\.note) == ["90% · 1h", "0% · 1h"])
        #expect(group.windows[1].segments.map(\.note) == ["34% · 1d", "20%"])
        #expect(group.windows[0].segments[0].name == "ana@example.com")
        #expect(group.windows[0].segments[0].words == "90% left, resets in 1h")
    }

    @Test("The short name is the part before the @, unless two accounts share it")
    func labels() {
        #expect(NeonSegment.labels(for: ["ana@a.com", "ops@a.com", "Team"]) == ["ana", "ops", "Team"])
        #expect(NeonSegment.labels(for: ["ana@a.com", "ana@b.com", "ops@a.com"]) == ["ana@a.com", "ana@b.com", "ops"])
        #expect(NeonSegment.labels(for: ["@a.com"]) == ["@a.com"])
    }

    @Test("Many accounts take several even lines, in their order")
    func lines() {
        func counts(_ count: Int, _ perLine: Int) -> [Int] {
            let segments = (0..<count).map { NeonSegment(id: "\($0)", name: "", condition: .open, left: 1) }
            let lines    = PoolSegments.lines(of: segments, perLine: perLine)
            #expect(lines.flatMap(\.self) == segments)
            return lines.map(\.count)
        }
        #expect(counts(0, 4) == [])
        #expect(counts(1, 4) == [1])
        #expect(counts(4, 4) == [4])
        #expect(counts(5, 4) == [3, 2])
        #expect(counts(4, 3) == [2, 2])
        #expect(counts(9, 4) == [3, 3, 3])
    }

    @Test("A limit of one model is told only where there is no other, and by its name")
    func perModel() throws {
        let single = window(.perModel, 0.1, label: "Gemini Pro")
        #expect(try group(account("a", [single, window(.weekly, 0.8)])).accounts.first?.left == 0.8)

        let alone = try #require(group(account("a", [single])).accounts.first)
        #expect(alone.left == 0.1 && alone.level == .low)
        #expect(alone.words == "Gemini Pro: 10% left, resets in 1h")
    }

    @Test("One that was refused, waits or tells nothing says so in place of a figure")
    func notices() throws {
        func part(_ health: CLIProxyAccountHealth, _ windows: [CLIProxyQuotaWindow] = []) throws -> NeonSegment {
            try #require(group(account("a", health: health, windows)).accounts.first)
        }
        let quota = [window(.weekly, 0.8)]

        let refused = try part(.authenticationFailure(reason: "401 {json}"), quota)
        #expect(refused.condition == .refused && refused.note == "Sign in again")
        #expect(!refused.tooltip.contains("401"))

        let paused = try part(.rateLimited(retryAfter: now.addingTimeInterval(780), reason: nil), quota)
        #expect(paused.condition == .paused && paused.note == "Back in 13m")

        let endless = try part(.temporarilyUnavailable(retryAfter: nil, reason: nil), quota)
        #expect(endless.condition == .paused && endless.note == "Paused")

        // The wait is over.
        let back = try part(.rateLimited(retryAfter: now.addingTimeInterval(-1), reason: nil), quota)
        #expect(back.condition == .open && back.note == "80% · 1h")

        #expect(try part(.healthy).note == "No quota data")
        #expect(try part(.unknownError(reason: "x")).note == "Unavailable")
    }

    @Test("Nothing left is told as such, also when only its provider knows")
    func spent() throws {
        let resets = now.addingTimeInterval(1_800)
        let out    = CLIProxyAccountHealth.quotaExhausted(resetsAt: resets, reason: nil)

        // One limit is at its end; the other is told as it is.
        let used = try group(account("a", health: out, [window(.fiveHour, 0), window(.weekly, 0.6)]))
        #expect(used.windows.flatMap(\.segments).map(\.condition) == [.spent, .open])
        #expect(used.windows.flatMap(\.segments).map(\.note) == ["0% · 1h", "60% · 1h"])
        #expect(used.accounts.first?.level == .critical)

        let blocked = try group(account("a", health: out))
        #expect(blocked.accounts.first?.condition == .spent && blocked.accounts.first?.note == "Back in 30m")

        // Stopped although every figure says there is some left.
        let early = try group(account("a", health: .quotaExhausted(resetsAt: nil, reason: nil), [window(.weekly, 0.3)]))
        #expect(early.windows.first?.segments.first?.fill == 0)
        #expect(early.windows.first?.segments.first?.note == "Limit reached")
    }

    @Test("An old figure tells its age")
    func stale() throws {
        let part = try group(account("a", isStale: true, [window(.weekly, 0.5)])).windows[0].segments[0]
        #expect(part.tooltip == "a@example.com\n50% left, resets in 1h\nLast read 10m ago")
    }

    // MARK: - Words

    @Test("What is left is never called nothing while there is some")
    func percent() {
        #expect(PoolWording.percent(0) == "0%")
        #expect(PoolWording.percent(0.004) == "<1%")
        #expect(PoolWording.percent(0.684) == "68%")
        #expect(PoolWording.percent(1.2) == "100%")
    }

    @Test("A time that is past is not told, and one just now has no figure")
    func times() {
        #expect(PoolWording.left(0.68, resetsAt: now.addingTimeInterval(8_640), at: now) == "68% left, resets in 2h 24m")
        #expect(PoolWording.left(0.68, resetsAt: now.addingTimeInterval(-5), at: now) == "68% left")
        #expect(PoolWording.age(of: now.addingTimeInterval(-59), at: now) == "just now")
        #expect(PoolWording.age(of: now.addingTimeInterval(-240), at: now) == "4m ago")
    }
}
