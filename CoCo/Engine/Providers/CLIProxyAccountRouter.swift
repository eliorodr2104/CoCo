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

    func allHealthStates(
        for accounts: [CLIProxyDirectLaunchConfig.Account],
        at now      : Date = .now
    ) -> [String: CLIProxyAccountHealth] {
        var states: [String: CLIProxyAccountHealth] = [:]
        for account in accounts {
            states[account.id] = account.isEnabled ? health(for: account.id, at: now) : .disabled
        }
        return states
    }

    /// Returns enabled, usable accounts ordered according to `strategy`, excluding accounts already tried in this turn.
    func orderedCandidates(
        from accounts : [CLIProxyDirectLaunchConfig.Account],
        strategy      : CLIProxyRoutingStrategy,
        fixedAccountID: String? = nil,
        sessionID     : String? = nil,
        excluding     : Set<String> = [],
        at now        : Date = .now
    ) -> [CLIProxyDirectLaunchConfig.Account] {
        let enabled = accounts.filter { $0.isEnabled && !excluding.contains($0.id) }
        guard !enabled.isEmpty else { return [] }

        switch strategy {
        case .fixed:
            let target: CLIProxyDirectLaunchConfig.Account? = {
                if let fixedAccountID, !fixedAccountID.isEmpty {
                    return enabled.first { $0.id == fixedAccountID }
                }
                return enabled.first
            }()
            guard let target, health(for: target.id, at: now).isUsable(at: now) else {
                return []
            }
            return [target]

        case .firstAvailable:
            return enabled.filter { health(for: $0.id, at: now).isUsable(at: now) }

        case .roundRobin:
            let usable = enabled.filter { health(for: $0.id, at: now).isUsable(at: now) }
            return rotated(usable)

        case .sessionAffinity:
            let usable = enabled.filter { health(for: $0.id, at: now).isUsable(at: now) }
            guard !usable.isEmpty else { return [] }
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

    func setHealth(
        _ state      : CLIProxyAccountHealth,
        for accountID: String
    ) {
        healthByAccountID[accountID] = state
    }

    func clearSession(_ sessionID: String) {
        sessionBindings.removeValue(forKey: sessionID)
    }

    func boundAccountID(for sessionID: String) -> String? {
        sessionBindings[sessionID]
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
