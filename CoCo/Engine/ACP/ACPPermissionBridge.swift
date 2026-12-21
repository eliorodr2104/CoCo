#if os(macOS)
import Foundation
import Observation

/// Bridges agent-initiated `session/request_permission` callbacks to an observable SwiftUI banner,
/// suspending the ACP client until the user picks an option or cancels.
@Observable
@MainActor
final class ACPPermissionBridge: ACPPermissionHandling {

    private(set) var pendingRequest: ACPPermissionRequest?

    var onChange: ((ACPPermissionRequest?) -> Void)?

    private var continuation: CheckedContinuation<String?, Never>?

    nonisolated func chooseOption(for request: ACPPermissionRequest) async -> String? {
        await presentAndAwait(request)
    }

    func respond(optionID: String?) {
        let active = continuation
        continuation   = nil
        pendingRequest = nil
        onChange?(nil)
        active?.resume(returning: optionID)
    }

    func cancelPending() {
        respond(optionID: nil)
    }

    private func presentAndAwait(_ request: ACPPermissionRequest) async -> String? {
        // Cancel any superseded request so no continuation ever leaks.
        cancelPending()
        return await withCheckedContinuation { next in
            continuation   = next
            pendingRequest = request
            onChange?(request)
        }
    }
}
#endif
