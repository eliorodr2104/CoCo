#if os(macOS)
import Foundation

/// Everything the pane shows of an agent, read at one moment.
nonisolated struct ProviderAgent: Sendable, Equatable {

    let result     : ProviderDiscoveryResult
    var version    : String?
    /// What it is started with; nil when CoCo has no way to start it.
    var profile    : ProviderProfile?
    /// Where its ACP adapter is, when there is one and it is installed.
    var adapterPath: String?
    /// Nil when its place does not tell.
    var adapterVersion: String?
    /// Nil when it was not started since CoCo was opened.
    var connection : ProviderConnectionState?
    /// The last things its connection did, newest first.
    var events     : [ProviderDiagnosticEvent] = []

    /// The agents, in the order they are in. It is known before any of them is looked for, so none changes place once
    /// it is found. Those CoCo cannot start are last; servers have a section of their own.
    static let order: [ModelProvider] = {
        let agents = ModelProvider.allCases.filter { APIProfileKind(provider: $0) == nil }
        return agents.filter { ProviderProfile.defaultProfiles[$0] != nil }
            + agents.filter { ProviderProfile.defaultProfiles[$0] == nil }
    }()

    var provider: ModelProvider { result.provider }

    var availability: ProviderAvailability {
        ProviderAvailability(result: result, connection: connection)
    }

    /// It answered since CoCo was opened, and still does.
    var isLive: Bool { connection?.isReady == true }

    /// Where it is, or what it is looked for as.
    var place: String {
        if let path = result.resolvedPath { return (path as NSString).abbreviatingWithTildeInPath }

        return result.executable.isEmpty ? "Not available in chats yet" : result.executable
    }

    /// The whole line it is started with.
    var commandLine: String? {
        profile.map { ([$0.executable] + $0.arguments).joined(separator: " ") }
    }

    var adapter: ACPAdapterRecommendation? {
        ACPAdapterRecommendation.recommendation(for: provider)
    }

    var isUsingAdapter: Bool {
        adapter != nil && result.bridge == .acp
    }

    /// The person changed how it is started. Going through its adapter is no change of theirs.
    var isCustomized: Bool {
        guard let profile else { return false }

        return profile != ProviderProfile.defaultProfiles[provider] && profile != adapter?.makeACPProfile()
    }
}
#endif
