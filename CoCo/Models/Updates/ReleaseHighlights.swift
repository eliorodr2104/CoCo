import Foundation

/// What a version brought, for its first launch to show. A version without an entry here has nothing to show.
nonisolated struct ReleaseHighlights: Equatable, Sendable {

    let version: String
    let items  : [ReleaseHighlight]

    static let all: [ReleaseHighlights] = [v0_0_3]

    /// `0.0.3-beta.1` has the news of `0.0.3`.
    static func of(_ version: String) -> ReleaseHighlights? {
        let number = version.prefix { $0 != "-" }
        return all.first { $0.version == number }
    }

    private static let v0_0_3 = ReleaseHighlights(
        version: "0.0.3",
        items  : [
            ReleaseHighlight(
                title     : "Live Plan",
                symbolName: "list.bullet.indent",
                summary   : "The agent’s steps light up as it works, so you can see what is done and what comes next.",
                feature   : .livePlan
            ),
            ReleaseHighlight(
                title     : "Question Cards",
                symbolName: "questionmark.bubble",
                summary   : "When an agent needs a decision, it asks in the chat. Pick an answer or write your own.",
                feature   : .questionCard
            ),
            ReleaseHighlight(
                title     : "Permission Picker",
                symbolName: "hand.raised",
                summary   : "Choose how much an agent may do before it asks, right beside the model.",
                action    : ReleaseHighlight.Action(title: "Open Permissions Settings", tab: .permissions),
                feature   : .permissionPicker
            ),
            ReleaseHighlight(
                title     : "/ Commands",
                symbolName: "command",
                summary   : "Type / in the composer to find the agent’s own commands, skills and tools.",
                feature   : .commands
            ),
            ReleaseHighlight(
                title     : "API Profiles",
                symbolName: "point.3.connected.trianglepath.dotted",
                summary   : "Send Claude Code or Codex through CLIProxyAPI, Ollama, OpenRouter or a server of your own.",
                action    : ReleaseHighlight.Action(title: "Open Provider Settings", tab: .providers),
                feature   : .apiProfiles
            ),
            ReleaseHighlight(
                title     : "110–119 fps",
                symbolName: "speedometer",
                summary   : "Release builds on a 120 Hz M4 MacBook Pro. The bars were measured while recording the screen, which costs frames.",
                feature   : .frameRate
            ),
        ]
    )
}
