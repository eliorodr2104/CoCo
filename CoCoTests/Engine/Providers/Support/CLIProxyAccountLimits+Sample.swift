import Foundation
@testable import CoCo

extension CLIProxyAccountLimits {

    /// An account as the reader hands it over, with nothing to tell but what it is given.
    static func sample(
        _ id    : String,
        provider: String = "codex",
        health  : CLIProxyAccountHealth = .healthy,
        readAt  : Date,
        isStale : Bool = false,
        _ windows: [CLIProxyQuotaWindow] = []
    ) -> CLIProxyAccountLimits {
        CLIProxyAccountLimits(
            id            : id,
            authIndex     : id,
            providerKey   : provider,
            displayName   : "\(id)@example.com",
            email         : nil,
            plan          : nil,
            workspaceID   : nil,
            health        : health,
            routedModels  : nil,
            windows       : windows,
            metrics       : [],
            availability  : .available,
            checkedAt     : readAt,
            lastGoodAt    : nil,
            nextRetryAfter: nil,
            successCount  : 12,
            failedCount   : 3,
            isStaleReading: isStale
        )
    }
}
