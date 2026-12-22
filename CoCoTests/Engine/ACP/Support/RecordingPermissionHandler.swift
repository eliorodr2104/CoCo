import Foundation
@testable import CoCo

/// Deterministic `ACPPermissionHandling` test double that records requests and returns a scripted decision.
actor RecordingPermissionHandler: ACPPermissionHandling {

    private var recordedRequests: [ACPPermissionRequest] = []
    private let decision: @Sendable (ACPPermissionRequest) async -> String?

    init(decision: @escaping @Sendable (ACPPermissionRequest) async -> String?) {
        self.decision = decision
    }

    func chooseOption(for request: ACPPermissionRequest) async -> String? {
        recordedRequests.append(request)
        return await decision(request)
    }

    func requests() -> [ACPPermissionRequest] {
        recordedRequests
    }
}
