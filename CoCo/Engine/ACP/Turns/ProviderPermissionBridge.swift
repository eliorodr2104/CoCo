#if os(macOS)
import Foundation
import Observation

/// Bridges what agents ask in the middle of their work to observable state, suspending each client until the user
/// answers or cancels. A session that asks several permissions at once has them
/// presented one at a time, in order; sessions that run side by side wait apart.
@Observable
@MainActor
final class ProviderPermissionBridge: ProviderPermissionHandling {

    private struct Waiting {
        let request     : ProviderPermissionRequest
        let continuation: CheckedContinuation<String?, Never>
    }

    private var waiting  : [Waiting] = []
    private var questions: [UUID: CheckedContinuation<AgentInteraction.Resolution, Never>] = [:]

    /// Called when it is a request's turn to be answered.
    var onRequest: ((ProviderPermissionRequest) -> Void)?
    /// Called once for every request that was answered or cancelled, with the option it got.
    var onSettled: ((_ request: ProviderPermissionRequest, _ optionID: String?) -> Void)?

    /// Called with a question as soon as it is asked. Without it nobody could answer, and questions are cancelled.
    var onQuestion: ((_ question: AgentInteraction, _ sessionID: String, _ provider: ModelProvider) -> Void)?
    /// Called once for every question that was answered, skipped or withdrawn by its agent.
    var onQuestionSettled: ((_ questionID: UUID, _ resolution: AgentInteraction.Resolution) -> Void)?

    /// The oldest request still unanswered.
    var pendingRequest: ProviderPermissionRequest? {
        waiting.first?.request
    }

    func isPending(_ request: ProviderPermissionRequest) -> Bool {
        waiting.contains { $0.request == request }
    }

    nonisolated func chooseOption(for request: ProviderPermissionRequest) async -> String? {
        await withTaskCancellationHandler {
            await presentAndAwait(request)
        } onCancel: {
            Task { @MainActor in self.respond(to: request, optionID: nil) }
        }
    }

    nonisolated func answer(
        _ question  : AgentInteraction,
        in sessionID: String,
        of provider : ModelProvider
    ) async -> AgentInteraction.Resolution {
        await withTaskCancellationHandler {
            await ask(question, in: sessionID, of: provider)
        } onCancel: {
            Task { @MainActor in self.settle(question.id, with: .cancelled) }
        }
    }

    /// Gives a question its answer. False when nobody waits for it any more.
    @discardableResult
    func settle(_ questionID: UUID, with resolution: AgentInteraction.Resolution) -> Bool {
        guard let continuation = questions.removeValue(forKey: questionID) else { return false }

        onQuestionSettled?(questionID, resolution)
        continuation.resume(returning: resolution)
        return true
    }

    private func ask(
        _ question  : AgentInteraction,
        in sessionID: String,
        of provider : ModelProvider
    ) async -> AgentInteraction.Resolution {
        await withCheckedContinuation { continuation in
            // Withdrawn before it got here, it would find nothing to settle later.
            guard !Task.isCancelled, let onQuestion else {
                continuation.resume(returning: .cancelled)
                return
            }
            questions[question.id] = continuation
            onQuestion(question, sessionID, provider)
        }
    }

    /// Answers `request` and presents what its session asked next. False when nobody waits for it any more.
    @discardableResult
    func respond(
        to request: ProviderPermissionRequest,
        optionID  : String?
    ) -> Bool {
        guard let index = waiting.firstIndex(where: { $0.request == request }) else { return false }

        let wasPresented = index == waiting.firstIndex { Self.sharesSession($0.request, request) }
        let settled      = waiting.remove(at: index)
        onSettled?(settled.request, optionID)
        settled.continuation.resume(returning: optionID)
        if wasPresented, let next = waiting.first(where: { Self.sharesSession($0.request, request) }) {
            onRequest?(next.request)
        }
        return true
    }

    /// Answers the oldest request.
    func respond(optionID: String?) {
        guard let pendingRequest else { return }

        respond(to: pendingRequest, optionID: optionID)
    }

    func cancelPending() {
        // All at once, so that none is presented only to be cancelled.
        let cancelled = waiting
        waiting = []
        for entry in cancelled {
            onSettled?(entry.request, nil)
            entry.continuation.resume(returning: nil)
        }
    }

    private func presentAndAwait(_ request: ProviderPermissionRequest) async -> String? {
        await withCheckedContinuation { continuation in
            guard !Task.isCancelled else {
                continuation.resume(returning: nil)
                return
            }
            let isFirst = !waiting.contains { Self.sharesSession($0.request, request) }
            waiting.append(Waiting(request: request, continuation: continuation))
            if isFirst { onRequest?(request) }
        }
    }

    private static func sharesSession(_ one: ProviderPermissionRequest, _ other: ProviderPermissionRequest) -> Bool {
        one.sessionID == other.sessionID && one.provider == other.provider
    }
}
#endif
