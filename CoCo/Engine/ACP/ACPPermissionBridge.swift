#if os(macOS)
import Foundation
import Observation

/// Bridges agent-initiated `session/request_permission` callbacks to observable state, suspending each
/// ACP client until the user picks an option or cancels. Sessions that run side by side wait apart.
@Observable
@MainActor
final class ACPPermissionBridge: ACPPermissionHandling {

    private struct Waiting {
        let request     : ACPPermissionRequest
        let continuation: CheckedContinuation<String?, Never>
    }

    private var waiting: [Waiting] = []

    var onRequest: ((ACPPermissionRequest) -> Void)?
    /// Called once for every request that was answered, cancelled or superseded.
    var onSettled: ((ACPPermissionRequest) -> Void)?

    /// The oldest request still unanswered.
    var pendingRequest: ACPPermissionRequest? {
        waiting.first?.request
    }

    func isPending(_ request: ACPPermissionRequest) -> Bool {
        waiting.contains { $0.request == request }
    }

    nonisolated func chooseOption(for request: ACPPermissionRequest) async -> String? {
        await presentAndAwait(request)
    }

    func respond(
        to request: ACPPermissionRequest,
        optionID  : String?
    ) {
        guard let index = waiting.firstIndex(where: { $0.request == request }) else { return }

        let settled = waiting.remove(at: index)
        onSettled?(settled.request)
        settled.continuation.resume(returning: optionID)
    }

    /// Answers the oldest request.
    func respond(optionID: String?) {
        guard let pendingRequest else { return }

        respond(to: pendingRequest, optionID: optionID)
    }

    func cancelPending() {
        for entry in waiting {
            respond(to: entry.request, optionID: nil)
        }
    }

    private func presentAndAwait(_ request: ACPPermissionRequest) async -> String? {
        // A session asks one thing at a time: cancel what it superseded so no continuation ever leaks.
        for entry in waiting
        where entry.request.sessionID == request.sessionID && entry.request.provider == request.provider {
            respond(to: entry.request, optionID: nil)
        }
        return await withCheckedContinuation { continuation in
            waiting.append(Waiting(request: request, continuation: continuation))
            onRequest?(request)
        }
    }
}
#endif
