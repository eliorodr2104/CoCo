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
                feature   : .livePlan
            ),
            ReleaseHighlight(
                title     : "Question Cards",
                symbolName: "questionmark.bubble",
                feature   : .questionCard
            ),
            ReleaseHighlight(
                title     : "Permission Picker",
                symbolName: "hand.raised",
                action    : ReleaseHighlight.Action(title: "Open Permissions Settings", tab: .permissions),
                feature   : .permissionPicker
            ),
            ReleaseHighlight(
                title     : "/ Commands",
                symbolName: "command",
                feature   : .commands
            ),
            ReleaseHighlight(
                title     : "API Profiles",
                symbolName: "point.3.connected.trianglepath.dotted",
                action    : ReleaseHighlight.Action(title: "Open Provider Settings", tab: .providers),
                feature   : .apiProfiles
            ),
            ReleaseHighlight(
                title     : "110–119 fps",
                symbolName: "speedometer",
                feature   : .frameRate
            ),
        ]
    )
}
