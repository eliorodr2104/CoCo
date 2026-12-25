import Foundation

/// One thing a version brought: its name, a line or two about it, and a sketch of it.
nonisolated struct ReleaseHighlight: Identifiable, Equatable, Sendable {

    /// Where it can be set up.
    struct Action: Equatable, Sendable {
        let title: String
        let tab  : SettingsTab
    }

    let title     : String
    let symbolName: String
    let summary   : String
    var action    : Action?
    let sketch    : HighlightSketch

    var id: String { title }
}
