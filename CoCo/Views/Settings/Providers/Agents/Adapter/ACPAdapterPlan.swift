#if os(macOS)
/// What npm is about to be asked for, as the person agrees to it. It stays the same while it is done.
nonisolated struct ACPAdapterPlan: Sendable, Equatable, Identifiable {

    let adapter  : ACPAdapterRecommendation
    /// The version that is there now, when one is and it tells.
    var installed: String?
    /// The newer version to put in its place; nil to install npm's newest.
    var update   : ACPAdapterVersion?

    var id: ModelProvider { adapter.provider }

    private var agent: String { adapter.provider.title }

    var title: String {
        update == nil ? "Connect \(agent) with ACP" : "Update the ACP adapter of \(agent)"
    }

    var summary: String {
        update == nil
            ? "The adapter lets \(agent) talk to CoCo over the Agent Client Protocol"
            : "Your chats and your sign-in stay as they are"
    }

    /// From which to which, or npm's newest.
    var version: String {
        guard let update else { return "Latest" }

        return installed.map { "\($0) → \(update)" } ?? "\(update)"
    }

    /// Exactly what CoCo runs.
    var command: String { adapter.installCommand(of: update) }

    var actionTitle: String {
        update.map { "Update to \($0)" } ?? "Install & Connect"
    }
}
#endif
