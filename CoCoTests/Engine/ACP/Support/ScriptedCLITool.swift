#if os(macOS)
import Foundation
@testable import CoCo

/// Deterministic `CLIRunning` test double: prints what it is told to and ends when it is told to.
actor ScriptedCLITool: CLIRunning {

    nonisolated let lines: AsyncStream<Data>

    private nonisolated let yield: AsyncStream<Data>.Continuation
    private var status  : Int32?
    private var waiters : [CheckedContinuation<Void, Never>] = []
    private(set) var stopRequests = 0

    init() {
        (lines, yield) = AsyncStream.makeStream()
    }

    nonisolated func emit(_ line: String) {
        yield.yield(Data(line.utf8))
    }

    /// The moment the process is gone.
    func exit(_ status: Int32 = 0) {
        self.status = status
        yield.finish()
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }

    func result() async -> (status: Int32, diagnostics: String) {
        await gone()
        return (status ?? -1, "")
    }

    func stop() async {
        stopRequests += 1
        yield.finish()
        await gone()
    }

    private func gone() async {
        guard status == nil else { return }

        await withCheckedContinuation { waiters.append($0) }
    }
}
#endif
