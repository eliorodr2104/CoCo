import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Save scheduler")
struct SaveSchedulerTests {

    @Test("Changes that never pause are saved all the same, and a pause saves the last of them once")
    func savesDuringAStream() async throws {
        var value = 0
        var saved: [Int] = []
        let scheduler = SaveScheduler(delay: .milliseconds(200), maxWait: .milliseconds(400)) { saved.append(value) }

        let start = ContinuousClock.now
        while ContinuousClock.now - start < .milliseconds(1_500) {
            value += 1
            scheduler.noteChange()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!saved.isEmpty)
        // Far fewer than the changes.
        #expect(saved.count <= 4)

        let deadline = ContinuousClock.now + .seconds(3)
        while saved.last != value, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(saved.last == value)
        let count = saved.count
        try await Task.sleep(for: .milliseconds(500))
        #expect(saved.count == count)
    }

    @Test("Saves asked for during a save wait for it, and are one")
    func neverOverlaps() async {
        var running = 0
        var most    = 0
        var count   = 0
        let scheduler = SaveScheduler {
            running += 1
            most = max(most, running)
            try? await Task.sleep(for: .milliseconds(50))
            count   += 1
            running -= 1
        }
        let first = Task { await scheduler.saveNow() }
        while running == 0 { await Task.yield() }
        let others = (0..<5).map { _ in Task { await scheduler.saveNow() } }
        for save in [first] + others { await save.value }
        #expect(most == 1)
        #expect(count == 2)
    }
}
