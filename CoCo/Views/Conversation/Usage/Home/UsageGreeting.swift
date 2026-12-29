import Foundation

/// The words over a new chat: a welcome until the first turn taken in CoCo, a welcome back after it.
nonisolated struct UsageGreeting: Equatable, Sendable {

    let title : String
    let detail: String

    init(isReturning: Bool, hasProject: Bool) {
        title = isReturning ? "Welcome back" : "Welcome to CoCo"
        if !hasProject {
            detail = "Choose a project folder below to start."
        } else if isReturning {
            detail = "What should we build?"
        } else {
            detail = "Describe a task, or ask anything about this project."
        }
    }
}
