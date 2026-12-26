#if os(macOS)
import Foundation

extension AppServices {

    /// Works out anew what the next empty chat shows. An open one keeps what it has.
    func refreshUsageDigest() async {
        guard showsUsageOnNewChat, await hasReadyProvider() else {
            usageDigest = nil
            return
        }
        usageDigest = await usageHistoryDigest()
    }

    /// The history whether or not an empty chat shows it; nil when there is too little.
    func usageHistoryDigest() async -> UsageDigest? {
        await Self.digest(of: usageLedger.days() + importedUsage.days())
    }

    @concurrent
    private nonisolated static func digest(of days: [UsageDay]) async -> UsageDigest? {
        UsageDigest(days: days)
    }

    /// The server whose accounts answer the chats of `provider`; nil for any other, which has a plan of its own.
    func pool(for provider: ModelProvider) -> CLIProxyStore? {
        provider == .cliProxy ? apiProfiles.first { $0.kind == .cliProxy } : nil
    }

    /// The turns taken here in the last seven days.
    func usageWeek() async -> UsageWeek? {
        await UsageWeek(days: usageLedger.days())
    }

    private func hasReadyProvider() async -> Bool {
        let found  = await ProviderDiscoveryService.discover(profiles: acpRegistry.allProfiles())
        let states = await acpRegistry.states()
        return found.contains {
            ProviderAvailability(result: $0, connection: states[$0.provider]) == .ready
        }
    }

    /// Counts the turns of other apps' sessions again from scratch, and tells how many there are.
    func importUsage() async throws(UsageError) -> Int {
        let start = Calendar.current.date(byAdding: .weekOfYear, value: -UsageDigest.weeks, to: .now) ?? .distantPast
        let known = await Set(conversationStore.load().snapshot.sessionBindings.map(\.sessionID))
        let days: [UsageDay]
        do {
            days = try await sessionReader.days(since: start, excluding: known)
        } catch {
            throw .stopped
        }
        try await importedUsage.replace(with: days)
        await refreshUsageDigest()
        return days.reduce(0) { $0 + $1.turns }
    }

    func clearUsage() async throws(UsageError) {
        try await usageLedger.clear()
        await refreshUsageDigest()
    }

    func removeImportedUsage() async throws(UsageError) {
        try await importedUsage.clear()
        await refreshUsageDigest()
    }

    func usageExport() async throws(UsageError) -> UsageExportDocument {
        try await UsageExportDocument(
            data: UsageExport(own: usageLedger.days(), imported: importedUsage.days()).json()
        )
    }
}
#endif
