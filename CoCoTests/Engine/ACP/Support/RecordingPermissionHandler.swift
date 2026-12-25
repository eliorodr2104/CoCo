import Foundation
@testable import CoCo

/// Deterministic `ProviderPermissionHandling` test double that records requests and returns a scripted decision.
actor RecordingPermissionHandler: ProviderPermissionHandling {

    private var recordedRequests: [ProviderPermissionRequest] = []
    private let decision: @Sendable (ProviderPermissionRequest) async -> String?

    init(decision: @escaping @Sendable (ProviderPermissionRequest) async -> String?) {
        self.decision = decision
    }

    func chooseOption(for request: ProviderPermissionRequest) async -> String? {
        recordedRequests.append(request)
        return await decision(request)
    }

    func requests() -> [ProviderPermissionRequest] {
        recordedRequests
    }
}
