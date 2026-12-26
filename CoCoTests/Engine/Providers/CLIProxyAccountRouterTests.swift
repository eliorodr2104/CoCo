#if os(macOS)
import Foundation
import Testing
@testable import CoCo

struct CLIProxyAccountRouterTests {

    private func account(_ id: String, enabled: Bool = true) -> CLIProxyDirectLaunchConfig.Account {
        let urlString = "https://\(id).test"
        return CLIProxyDirectLaunchConfig.Account(
            id             : id,
            label          : id,
            baseURLString  : urlString,
            origin         : urlString + ":443",
            keyRef         : nil,
            isEnabled      : enabled,
            weight         : 1,
            pinnedAuthIndex: nil
        )
    }

    @Test("Fixed strategy pins to the selected account and refuses failover when unhealthy")
    func fixedStrategy() async {
        let router = CLIProxyAccountRouter()
        let accounts = [account("a"), account("b")]

        let initial = await router.orderedCandidates(from: accounts, strategy: .fixed, fixedAccountID: "b")
        #expect(initial.map(\.id) == ["b"])

        await router.recordFailure(accountID: "b", error: .unauthorized(status: 401, sentKey: true))
        let afterFailure = await router.orderedCandidates(from: accounts, strategy: .fixed, fixedAccountID: "b")
        #expect(afterFailure.isEmpty)
    }

    @Test("First available keeps declared order and skips unhealthy or excluded accounts")
    func firstAvailable() async {
        let router = CLIProxyAccountRouter()
        let accounts = [account("a"), account("b"), account("c")]

        #expect(await router.orderedCandidates(from: accounts, strategy: .firstAvailable).map(\.id) == ["a", "b", "c"])
        await router.recordFailure(accountID: "a", error: .unauthorized(status: 401, sentKey: true))
        #expect(await router.orderedCandidates(from: accounts, strategy: .firstAvailable).map(\.id) == ["b", "c"])
        #expect(await router.orderedCandidates(from: accounts, strategy: .firstAvailable, excluding: ["b"]).map(\.id) == ["c"])
    }

    @Test("Round robin rotates across usable accounts using stable identity cursor")
    func roundRobin() async {
        let router = CLIProxyAccountRouter()
        let accounts = [account("a"), account("b"), account("c")]

        let first = await router.orderedCandidates(from: accounts, strategy: .roundRobin)
        #expect(first.map(\.id) == ["a", "b", "c"])
        await router.markSelected(accountID: "a", sessionID: nil)

        let second = await router.orderedCandidates(from: accounts, strategy: .roundRobin)
        #expect(second.map(\.id) == ["b", "c", "a"])
        await router.markSelected(accountID: "b", sessionID: nil)

        let third = await router.orderedCandidates(from: accounts, strategy: .roundRobin)
        #expect(third.map(\.id) == ["c", "a", "b"])
    }

    @Test("Session affinity sticks to the bound account and fails over cleanly when quota exhausts")
    func sessionAffinityAndFailover() async {
        let router = CLIProxyAccountRouter()
        let accounts = [account("a"), account("b"), account("c")]
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        await router.recordSuccess(accountID: "b", sessionID: "sess-1")
        let sticky = await router.orderedCandidates(from: accounts, strategy: .sessionAffinity, sessionID: "sess-1", at: now)
        #expect(sticky.first?.id == "b")

        await router.recordFailure(accountID: "b", error: .quotaExhausted(resetsAt: now.addingTimeInterval(300)), at: now)
        let failover = await router.orderedCandidates(from: accounts, strategy: .sessionAffinity, sessionID: "sess-1", at: now)
        #expect(failover.first?.id != "b")
        #expect(!failover.contains { $0.id == "b" })

        // Once the reset timestamp passes, account "b" recovers automatically.
        let recovered = await router.health(for: "b", at: now.addingTimeInterval(301))
        #expect(recovered == .healthy)
    }

    @Test("Disabled accounts are never selected and report disabled state")
    func disabledExcluded() async {
        let router = CLIProxyAccountRouter()
        let accounts = [account("a", enabled: false), account("b", enabled: true)]
        let states = await router.allHealthStates(for: accounts)
        #expect(states["a"] == .disabled)
        #expect(states["b"] == .healthy)
        let candidates = await router.orderedCandidates(from: accounts, strategy: .firstAvailable)
        #expect(candidates.map(\.id) == ["b"])
    }
}
#endif
