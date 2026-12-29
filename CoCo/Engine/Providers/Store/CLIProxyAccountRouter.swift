import Foundation

/// Tracks per-account health, identity-based round-robin position, and session affinity bindings
/// for CLIProxyAPI requests.
actor CLIProxyAccountRouter {

    private var healthByAccountID: [String: CLIProxyAccountHealth] = [:]
    private var lastPickedAccountID: String?
    private var sessionBindings: [String: String] = [:]

    func health(
        for accountID: String,
        at now       : Date = .now
    ) -> CLIProxyAccountHealth {
        guard let current = healthByAccountID[accountID] else { return .healthy }
        if current.isUsable(at: now), current != .healthy {
            healthByAccountID[accountID] = .healthy
            return .healthy
        }
        return current
    }

    /// Returns enabled accounts ordered according to `strategy`, excluding accounts already tried in this turn. Those
    /// known to be out are left aside only while another can answer: what is known may be old, or about one model, and
    /// a server alone would stay shut out after a single error.
    func orderedCandidates(
        from accounts : [CLIProxyDirectLaunchConfig.Account],
        strategy      : CLIProxyRoutingStrategy,
        fixedAccountID: String? = nil,
        sessionID     : String? = nil,
        excluding     : Set<String> = [],
        at now        : Date = .now
    ) -> [CLIProxyDirectLaunchConfig.Account] {
        let enabled = accounts.filter { $0.isEnabled && !excluding.contains($0.id) }
        let healthy = enabled.filter { health(for: $0.id, at: now).isUsable(at: now) }
        let usable  = healthy.isEmpty ? enabled : healthy

        switch strategy {
        case .fixed:
            guard let fixedAccountID, !fixedAccountID.isEmpty else { return Array(enabled.prefix(1)) }
            return enabled.filter { $0.id == fixedAccountID }

        case .firstAvailable:
            return usable

        case .roundRobin:
            return rotated(usable)

        case .sessionAffinity:
            if let sessionID,
               let boundID = sessionBindings[sessionID],
               let boundIndex = usable.firstIndex(where: { $0.id == boundID }) {
                let bound = usable[boundIndex]
                var rest = usable
                rest.remove(at: boundIndex)
                return [bound] + rotated(rest)
            }
            return rotated(usable)
        }
    }

    /// Picks the next single candidate and advances the round-robin cursor atomically.
    func markSelected(
        accountID: String,
        sessionID: String?
    ) {
        lastPickedAccountID = accountID
        if let sessionID, !sessionID.isEmpty {
            sessionBindings[sessionID] = accountID
        }
    }

    /// Records a successful request. Returns `true` when the account recovered from a non-healthy state.
    @discardableResult
    func recordSuccess(
        accountID: String,
        sessionID: String?
    ) -> Bool {
        let previous = healthByAccountID[accountID] ?? .healthy
        healthByAccountID[accountID] = .healthy
        lastPickedAccountID = accountID
        if let sessionID, !sessionID.isEmpty {
            sessionBindings[sessionID] = accountID
        }
        return previous != .healthy
    }

    /// Records an upstream error. Returns the new health state if it transitioned.
    @discardableResult
    func recordFailure(
        accountID: String,
        error    : CLIProxyError,
        at now   : Date = .now
    ) -> CLIProxyAccountHealth? {
        guard let next = error.accountHealth(at: now) else { return nil }
        let previous = healthByAccountID[accountID]
        healthByAccountID[accountID] = next
        return previous?.category == next.category ? nil : next
    }

    private func rotated(_ usable: [CLIProxyDirectLaunchConfig.Account]) -> [CLIProxyDirectLaunchConfig.Account] {
        guard usable.count > 1,
              let lastPickedAccountID,
              let lastIndex = usable.firstIndex(where: { $0.id == lastPickedAccountID }) else {
            return usable
        }
        let nextIndex = (lastIndex + 1) % usable.count
        return Array(usable[nextIndex...]) + Array(usable[..<nextIndex])
    }
}
