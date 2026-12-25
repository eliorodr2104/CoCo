import Foundation

/// One thing a version brought: its name, a line or two about it, and which of the app's own parts shows it.
nonisolated struct ReleaseHighlight: Identifiable, Equatable, Sendable {

    /// Where it can be set up.
    struct Action: Equatable, Sendable {
        let title: String
        let tab  : SettingsTab
    }

    enum Feature: Equatable, Sendable {
        case livePlan
        case questionCard
        case permissionPicker
        case commands
        case apiProfiles
        case frameRate
    }

    let title     : String
    let symbolName: String
    let summary   : String
    var action    : Action?
    let feature   : Feature

    var id: String { title }
}
