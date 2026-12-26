#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct CLIProxyLimitsViewTests {

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func sampleSnapshot(
        fetchedAt: Date? = nil,
        error    : String? = nil,
        isStale  : Bool = false,
        authError: Bool = false
    ) -> CLIProxyLimitsSnapshot {
        let account = CLIProxyAccountLimits(
            id            : "acct-1",
            authIndex     : "idx-1",
            providerKey   : "codex",
            displayName   : "work@example.com",
            email         : "work@example.com",
            plan          : "Pro",
            workspaceID   : "ws-1",
            health        : .healthy,
            routedModels  : ["gpt-4.1"],
            windows       : [
                CLIProxyQuotaWindow(
                    id           : "five_hour",
                    kind         : .fiveHour,
                    label        : "5-hour",
                    usedFraction : 0.4,
                    resetsAt     : now.addingTimeInterval(3_600)
                )
            ],
            metrics       : [],
            availability  : authError ? .authError(reason: "Expired token") : .available,
            checkedAt     : fetchedAt ?? now,
            lastGoodAt    : fetchedAt ?? now,
            nextRetryAfter: nil,
            successCount  : 12,
            failedCount   : 1,
            isStaleReading: isStale
        )
        let summary = CLIProxyLimitsParser.summarize(accounts: [account], at: now)
        return CLIProxyLimitsSnapshot(
            endpointOrigin       : "https://proxy.example.com:443",
            managementVersion    : .v8,
            serverRoutingStrategy: "round-robin",
            accounts             : [account],
            summary              : summary,
            fetchedAt            : fetchedAt ?? now,
            error                : error,
            isAuthError          : authError
        )
    }

    private func renderSize<V: View>(_ view: V) -> CGSize {
        let host = NSHostingView(rootView: view.environment(\.cocoTheme, .graphite))
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 320)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }

    @Test("Limits section renders loading, current, stale, unavailable, and auth-error states without crashing")
    func limitsSectionStates() {
        let current = sampleSnapshot()
        let stale = sampleSnapshot(fetchedAt: now.addingTimeInterval(-3_600), error: "timeout", isStale: true)

        let states: [CLIProxyLimitsLoadState] = [
            .idle,
            .loading(previous: nil),
            .loading(previous: current),
            .loaded(current),
            .loaded(stale),
            .failed(message: "Server unreachable", isAuthError: false, previous: nil),
            .failed(message: "Unauthorized", isAuthError: true, previous: current),
        ]

        for state in states {
            let size = renderSize(
                CLIProxyLimitsSection(
                    state           : state,
                    hasManagementKey: true,
                    isEnabled       : true,
                    onRefresh       : {},
                    now             : now
                )
            )
            #expect(size.width >= 0 && size.height > 0)
        }
    }

    @Test("Usage popover section renders loading, current, stale, unavailable, and auth-error states")
    func usagePopoverStates() {
        let current = sampleSnapshot()
        let stale = sampleSnapshot(fetchedAt: now.addingTimeInterval(-3_600), isStale: true)

        let states: [CLIProxyLimitsLoadState] = [
            .idle,
            .loading(previous: current),
            .loaded(current),
            .loaded(stale),
            .failed(message: "Unavailable", isAuthError: false, previous: nil),
            .failed(message: "Bad management key", isAuthError: true, previous: nil),
        ]

        for state in states {
            let size = renderSize(
                CLIProxyUsagePopoverSection(
                    state           : state,
                    routingStrategy : .sessionAffinity,
                    hasManagementKey: true,
                    modelID         : "gpt-4.1",
                    onRefresh       : {},
                    now             : now
                )
            )
            #expect(size.width >= 0 && size.height > 0)
        }
    }

    @Test("Snapshot freshness distinguishes current, stale, and unavailable")
    func freshnessClassification() {
        let current = sampleSnapshot()
        #expect(current.freshness(at: now) == .current)

        let old = sampleSnapshot(fetchedAt: now.addingTimeInterval(-1_000))
        if case .stale = old.freshness(at: now) {
            // Expected
        } else {
            Issue.record("Expected stale for aged snapshot")
        }

        let emptyError = CLIProxyLimitsSnapshot(
            endpointOrigin       : "https://proxy.example.com:443",
            managementVersion    : nil,
            serverRoutingStrategy: nil,
            accounts             : [],
            summary              : CLIProxyLimitsParser.summarize(accounts: [], at: now),
            fetchedAt            : now,
            error                : "Connection refused",
            isAuthError          : false
        )
        #expect(emptyError.freshness(at: now) == .unavailable(reason: "Connection refused"))
    }

    @Test("Pooled quota views and home strip render multi-account Session and Weekly cards cleanly")
    func pooledViewsRender() {
        let snapshot = sampleSnapshot()
        let groups = CLIProxyPooledLimits.build(from: snapshot.accounts, at: now)
        #expect(groups.count == 1)

        let pooledSize = renderSize(CLIProxyPooledLimitsView(groups: groups, now: now))
        #expect(pooledSize.width >= 0 && pooledSize.height > 0)

        let slot = groups[0].windows[0].slots[0]
        let tileSize = renderSize(CLIProxyPooledAccountTile(slot: slot, compact: false, now: now))
        let compactTileSize = renderSize(CLIProxyPooledAccountTile(slot: slot, compact: true, now: now))
        #expect(tileSize.width > 0 && tileSize.height > 0)
        #expect(compactTileSize.width > 0 && compactTileSize.height > 0)

        let homeStripSize = renderSize(CLIProxyHomeLimitsStrip(groups: groups, now: now))
        #expect(homeStripSize.width > 0 && homeStripSize.height > 0)

        let filteredPopoverSize = renderSize(
            CLIProxyUsagePopoverSection(
                state           : .loaded(snapshot),
                routingStrategy : nil,
                hasManagementKey: true,
                modelID         : "",
                filterProvider  : .codex,
                onRefresh       : {},
                now             : now
            )
        )
        #expect(filteredPopoverSize.width >= 0 && filteredPopoverSize.height > 0)
    }
}
#endif
