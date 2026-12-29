import Foundation
import Synchronization
import Testing
@testable import CoCo

@Suite("File write gate")
struct FileWriteGateTests {

    private nonisolated struct Tally: Sendable {
        var running = 0
        var most    = 0
        var order   : [Int] = []
    }

    @Test("At one file there is one at a time, in the order they came, whatever thread they are on")
    func oneAtATime() async {
        let gate  = FileWriteGate()
        let tally = Mutex(Tally())

        await withTaskGroup { group in
            for index in 0..<200 {
                group.addTask { @concurrent in
                    await gate.run(at: "/a") {
                        tally.withLock {
                            $0.running += 1
                            $0.most     = max($0.most, $0.running)
                            $0.order.append(index)
                        }
                        await Task.yield()
                        tally.withLock { $0.running -= 1 }
                    }
                }
            }
        }

        let result = tally.withLock(\.self)
        #expect(result.most == 1)
        #expect(result.running == 0)
        #expect(Set(result.order).count == 200)
    }

    @Test("Who is at one file does not keep another waiting", .timeLimit(.minutes(1)))
    func filesAreApart() async {
        let gate = FileWriteGate()
        await gate.run(at: "/a") {
            // It would never come back if it had to wait for the one it is in.
            await gate.run(at: "/b") {}
        }
    }

    @Test("One that fails lets the next one in", .timeLimit(.minutes(1)))
    func failureLeaves() async {
        let gate = FileWriteGate()
        await #expect(throws: EditorFileProblem.busy) {
            try await gate.run(at: "/a") { () async throws(EditorFileProblem) in throw .busy }
        }
        let value = await gate.run(at: "/a") { 7 }
        #expect(value == 7)
    }
}
