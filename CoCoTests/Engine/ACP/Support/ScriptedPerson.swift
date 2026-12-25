#if os(macOS)
import Foundation
@testable import CoCo

/// Somebody at the app's own bridge: gives the scripted answers one after the other, and leaves what comes after open.
@MainActor
final class ScriptedPerson {

    let bridge = ProviderPermissionBridge()
    private(set) var questions: [AgentInteraction] = []
    private(set) var sessions : [String] = []
    private(set) var settled  : [UUID: AgentInteraction.Resolution] = [:]

    init(answers: [AgentInteraction.Resolution] = []) {
        var answers = answers
        bridge.onQuestion = { [unowned self] question, sessionID, _ in
            questions.append(question)
            sessions.append(sessionID)
            if !answers.isEmpty { bridge.settle(question.id, with: answers.removeFirst()) }
        }
        bridge.onQuestionSettled = { [unowned self] id, resolution in settled[id] = resolution }
    }

    /// The question on the `count`th card, once it is asked.
    func question(_ count: Int = 1) async -> AgentInteraction? {
        await wait { self.questions.count >= count }
        return questions.count >= count ? questions[count - 1] : nil
    }

    /// What became of the `count`th card, once something did.
    func outcome(_ count: Int = 1) async -> AgentInteraction.Resolution? {
        guard let id = await question(count)?.id else { return nil }

        await wait { self.settled[id] != nil }
        return settled[id]
    }

    private func wait(_ isDone: () -> Bool) async {
        let limit = ContinuousClock.now + .seconds(5)
        while !isDone(), ContinuousClock.now < limit { try? await Task.sleep(for: .milliseconds(5)) }
    }
}

nonisolated extension AgentInteraction.Resolution {

    static func picked(_ ids: String..., other: String? = nil) -> Self {
        .answered(optionIDs: ids, labels: ids, otherText: other)
    }
}
#endif
