import Foundation

/// The permission modes of a session: the ones there are, and the one it is in.
nonisolated struct PermissionModes: Sendable, Hashable, Codable {

    let offered: [PermissionMode]
    /// The one a session begins in, and goes back to once nothing is chosen any more.
    let initial: String
    private(set) var current: String
    /// What the person chose last. An agent can also leave a mode by itself, as after a plan was approved.
    private(set) var chosen : String?

    init(
        offered: [PermissionMode],
        initial: String
    ) {
        self.offered = offered
        self.initial = initial
        self.current = initial
    }

    /// The `modes` of an ACP session, or nil when the agent has none.
    init?(acp modes: JSONValue?) {
        let offered = (modes?["availableModes"]?.arrayValue ?? []).compactMap { mode -> PermissionMode? in
            guard let id = mode["id"]?.stringValue, !id.isEmpty else { return nil }

            return PermissionMode(id: id, title: mode["name"]?.stringValue ?? id, detail: mode["description"]?.stringValue)
        }
        guard !offered.isEmpty, let current = modes?["currentModeId"]?.stringValue else { return nil }

        self.init(offered: offered, initial: current)
    }

    /// The mode a session is in when the person chooses none.
    var resting: String {
        chosen == nil ? current : initial
    }

    func title(of id: String) -> String {
        offered.first { $0.id == id }?.title ?? id
    }

    /// The mode to ask the agent for so that `choice` holds, or nil when it does already. One that is not offered is
    /// an error: the agent would go on in another, which may ask for less.
    func change(to choice: String?) throws(ACPError) -> String? {
        guard let choice else { return resting == current ? nil : resting }
        guard offered.contains(where: { $0.id == choice }) else {
            throw .notReady("The agent has no permission mode “\(choice)”. Choose another one beside the model.")
        }
        return choice == current ? nil : choice
    }

    /// The agent is in the mode `choice` stands for.
    mutating func choose(_ choice: String?) {
        current = choice ?? resting
        chosen  = choice
    }

    /// The agent went to another mode by itself.
    mutating func move(to mode: String) {
        current = mode
    }
}

nonisolated extension PermissionModes {

    /// For an agent that has none.
    static let none = PermissionModes(offered: [PermissionMode(id: "", title: "Agent’s default")], initial: "")

    /// Left out are the modes where Claude does not ask at all, or has a model decide.
    static let claude = PermissionModes(
        offered: [
            PermissionMode(id: "default", title: "Ask before changes", detail: "Asks before edits and commands."),
            PermissionMode(id: "acceptEdits", title: "Accept edits", detail: "Edits files without asking, and asks before most commands."),
            PermissionMode(id: "plan", title: "Plan", detail: "Reads and proposes. Changes nothing until you approve the plan."),
        ],
        initial: "default"
    )

    /// Codex's approval policies. Left out is `never`.
    static let codex = PermissionModes(
        offered: [
            PermissionMode(id: "on-request", title: "Ask when needed", detail: "Works in the project’s sandbox, and asks before leaving it."),
            PermissionMode(id: "untrusted", title: "Ask before commands", detail: "Only commands known to be safe run without asking."),
        ],
        initial: "on-request"
    )

    /// What is known before a session tells: an ACP agent names its modes only then.
    static func known(to bridge: ACPAgentProfile.BridgeKind) -> PermissionModes? {
        switch bridge {
            case .acp:       nil
            case .claudeCLI: .claude
            case .codexCLI:  .codex
        }
    }
}
