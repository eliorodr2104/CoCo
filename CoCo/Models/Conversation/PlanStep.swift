import Foundation

/// One step of the plan an agent works by, and how far it is with it.
nonisolated struct PlanStep: Sendable, Hashable {

    enum State: String, Sendable, Hashable, CaseIterable {
        case pending    = "[ ]"
        case inProgress = "[~]"
        case completed  = "[x]"
    }

    /// The most steps and characters kept of a plan, which is saved with the chat.
    static let limit = (steps: 60, characters: 300)

    let text : String
    let state: State

    init(_ text: String, _ state: State = .pending) {
        self.text  = String(text.prefix(Self.limit.characters)).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        self.state = state
    }

    /// An entry of ACP's `plan`, or a step of Codex's `turn/plan/updated`.
    init?(json: JSONValue) {
        guard let text = json["content"]?.stringValue ?? json["step"]?.stringValue ?? json["title"]?.stringValue else { return nil }

        let state: State = switch json["status"]?.stringValue {
        case "in_progress", "inProgress": .inProgress
        case "completed":                 .completed
        default:                          .pending
        }
        self.init(text, state)
        guard !self.text.isEmpty else { return nil }
    }

    /// A plan as the chat keeps it: a line for each step, after a box that says its state.
    static func written(_ steps: [PlanStep]) -> String {
        steps.prefix(limit.steps).map { "\($0.state.rawValue) \($0.text)" }.joined(separator: "\n")
    }

    static func read(_ plan: String) -> [PlanStep] {
        plan.split(separator: "\n").compactMap { line in
            State(rawValue: String(line.prefix(3))).map { PlanStep(String(line.dropFirst(4)), $0) }
        }
    }
}
