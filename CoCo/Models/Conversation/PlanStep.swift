import Foundation

/// One step of the plan an agent works by, and how far it is with it.
nonisolated struct PlanStep: Sendable, Hashable {

    enum State: String, Sendable, Hashable, CaseIterable {
        case pending    = "[ ]"
        case inProgress = "[~]"
        case completed  = "[x]"
    }

    /// The most steps kept of a plan, which is saved with the chat, and the most characters of what each says.
    static let limit = (steps: 60, characters: 300, detail: 600)
    /// What a line of a step's detail starts with in the chat's file. A step never starts with it, and a CoCo that
    /// knows no details leaves the line out.
    private static let margin = "    "

    let text  : String
    let state : State
    /// What the step is about, in the agent's own words, when it says more than the title.
    let detail: String?

    init(
        _ text : String,
        _ state: State = .pending,
        detail : String? = nil
    ) {
        self.text  = String(text.prefix(Self.limit.characters)).replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        self.state = state

        let lines = detail.map { String($0.prefix(Self.limit.detail)).split(whereSeparator: \.isNewline) } ?? []
        let words = lines
            .map { $0.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        self.detail = words.isEmpty || words == self.text ? nil : words
    }

    /// An entry of ACP's `plan`, or a step of Codex's `turn/plan/updated`.
    init?(json: JSONValue) {
        guard let text = json["content"]?.stringValue ?? json["step"]?.stringValue ?? json["title"]?.stringValue else { return nil }

        let state: State = switch json["status"]?.stringValue {
        case "in_progress", "inProgress": .inProgress
        case "completed":                 .completed
        default:                          .pending
        }
        let detail = ["detail", "details", "description", "explanation"].lazy.compactMap { json[$0]?.stringValue }.first
        self.init(text, state, detail: detail)
        guard !self.text.isEmpty else { return nil }
    }

    /// A plan as the chat keeps it: a line for each step, after a box that says its state, and under it those of its
    /// detail.
    static func written(_ steps: [PlanStep]) -> String {
        steps.prefix(limit.steps).flatMap { step in
            ["\(step.state.rawValue) \(step.text)"] + (step.detail?.split(separator: "\n").map { margin + $0 } ?? [])
        }.joined(separator: "\n")
    }

    static func read(_ plan: String) -> [PlanStep] {
        var steps: [PlanStep] = []
        for line in plan.split(separator: "\n") {
            if let state = State(rawValue: String(line.prefix(3))) {
                steps.append(PlanStep(String(line.dropFirst(4)), state))
            } else if line.hasPrefix(margin), let step = steps.last {
                let detail = [step.detail, String(line.dropFirst(margin.count))].compactMap(\.self).joined(separator: "\n")
                steps[steps.count - 1] = PlanStep(step.text, step.state, detail: detail)
            }
        }
        return steps
    }
}
