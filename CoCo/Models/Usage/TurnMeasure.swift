import Foundation

/// How a turn went, as measured by CoCo and reported by its agent.
nonisolated struct TurnMeasure: Sendable, Hashable {

    let seconds: Double
    let failed : Bool
    /// `nil` when the turn was stopped or the agent reported nothing.
    let usage  : TurnUsage?
}
