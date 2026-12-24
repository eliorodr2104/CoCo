#if os(macOS)
import Foundation
import Observation

/// Bridges agent-initiated `session/request_permission` callbacks to observable state, suspending each
/// ACP client until the user picks an option or cancels. A session that asks several things at once has them
/// presented one at a time, in order; sessions that run side by side wait apart.
@Observable
@MainActor
final class ACPPermissionBridge: ACPPermissionHandling {

    private struct Waiting {
        let request     : ACPPermissionRequest
        let continuation: CheckedContinuation<String?, Never>
    }

    private var waiting: [Waiting] = []

    /// Called when it is a request's turn to be answered.
    var onRequest: ((ACPPermissionRequest) -> Void)?
    /// Called once for every request that was answered or cancelled, with the option it got.
    var onSettled: ((_ request: ACPPermissionRequest, _ optionID: String?) -> Void)?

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

    /// Answers `request` and presents what its session asked next. False when nobody waits for it any more.
    @discardableResult
    func respond(
        to request: ACPPermissionRequest,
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

    private func presentAndAwait(_ request: ACPPermissionRequest) async -> String? {
        await withCheckedContinuation { continuation in
            let isFirst = !waiting.contains { Self.sharesSession($0.request, request) }
            waiting.append(Waiting(request: request, continuation: continuation))
            if isFirst { onRequest?(request) }
        }
    }

    private static func sharesSession(_ one: ACPPermissionRequest, _ other: ACPPermissionRequest) -> Bool {
        one.sessionID == other.sessionID && one.provider == other.provider
    }
}
#endif
