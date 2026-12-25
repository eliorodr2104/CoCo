#if os(macOS)
import Foundation
@testable import CoCo

/// Tells what a test has it tell, and remembers what it was asked. No network, no Sparkle.
@MainActor
final class FakeUpdater: SoftwareUpdating {

    enum Call: Equatable { case start, check, proceed, cancel }

    var onEvent  : ((UpdateEvent) -> Void)?
    var lastCheck: Date?
    var problem  : UpdateError?

    private(set) var calls: [Call] = []

    func start() throws(UpdateError) {
        calls.append(.start)
        if let problem { throw problem }
    }

    func check() { calls.append(.check) }
    func proceed() { calls.append(.proceed) }
    func cancel() { calls.append(.cancel) }

    func tell(_ events: UpdateEvent...) {
        events.forEach { onEvent?($0) }
    }
}
#endif
