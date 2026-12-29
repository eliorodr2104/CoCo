import Foundation
import Testing
@testable import CoCo

@MainActor
@Suite("Hunk glow")
struct HunkGlowTests {

    /// Time that goes on when it is told to.
    private final class Clock {

        private(set) var waits: [Duration] = []
        private var sleepers  : [CheckedContinuation<Void, Never>] = []

        func sleep(_ duration: Duration) async {
            await withCheckedContinuation { continuation in
                waits.append(duration)
                sleepers.append(continuation)
            }
        }

        /// Lets all of it pass, for whoever waited to go on.
        func pass() {
            let due = sleepers
            (waits, sleepers) = ([], [])
            for sleeper in due { sleeper.resume() }
        }
    }

    /// Who is woken can be a while on its way, however often this makes way for it.
    private func wait(until isDone: () -> Bool) async {
        let end = ContinuousClock.now + .seconds(10)
        while !isDone(), .now < end { await Task.yield() }
    }

    /// For what is not to come at all.
    private func rest() async {
        for _ in 0..<10 { await Task.yield() }
    }

    private func hunk(of provider: ModelProvider? = .claudeCode) -> EditorHunk {
        EditorHunk(id: UUID(), provider: provider, range: NSRange(location: 0, length: 1), before: "", after: "a", appliedAt: Date())
    }

    private func glow(_ clock: Clock, reducesMotion: Bool = false) -> HunkGlow {
        HunkGlow(sleep: { await clock.sleep($0) }, reducesMotion: { reducesMotion })
    }

    @Test("It holds for a while, fades and is gone, and then nothing is waited for")
    func fades() async throws {
        let clock   = Clock()
        let glow    = glow(clock)
        var changes = 0
        glow.onChange  = { changes += 1 }
        glow.isInSight = true
        let hunk = hunk()
        #expect(glow.isIdle && glow.latest == nil)

        glow.light([hunk])
        await wait { !clock.waits.isEmpty }
        #expect(clock.waits == [HunkGlow.hold] && !glow.isIdle && changes == 1)
        #expect(glow.lights[hunk.id]?.isFading == false && glow.latest?.provider == .claudeCode)

        clock.pass()
        await wait { !clock.waits.isEmpty }
        #expect(clock.waits == [HunkGlow.fade] && glow.lights[hunk.id]?.isFading == true && changes == 2)

        clock.pass()
        await wait { glow.isIdle }
        #expect(glow.lights.isEmpty && glow.isIdle && clock.waits.isEmpty && changes == 3)
    }

    @Test("With less motion it goes without fading")
    func goesAtOnce() async throws {
        let clock = Clock()
        let glow  = glow(clock, reducesMotion: true)
        glow.isInSight = true
        glow.light([hunk()])
        await wait { !clock.waits.isEmpty }
        #expect(glow.lights.count == 1 && clock.waits == [HunkGlow.hold])

        clock.pass()
        await wait { glow.isIdle }
        await rest()
        #expect(glow.lights.isEmpty && glow.isIdle && clock.waits.isEmpty)
    }

    @Test("What nobody can see yet waits for the person, and costs nothing")
    func waitsToBeSeen() async throws {
        let clock = Clock()
        let glow  = glow(clock)
        glow.light([hunk()])
        glow.light([hunk(of: .codex)])
        await rest()
        #expect(glow.lights.count == 2 && glow.isIdle && clock.waits.isEmpty)
        #expect(glow.latest?.provider == .codex)

        glow.isInSight = true
        await wait { !clock.waits.isEmpty }
        #expect(clock.waits == [HunkGlow.hold])
        // It goes on as the person looks elsewhere: they have seen it.
        glow.isInSight = false
        clock.pass()
        await wait { !clock.waits.isEmpty }
        clock.pass()
        await wait { glow.isIdle }
        #expect(glow.lights.isEmpty && glow.isIdle)
    }

    @Test("Each change has its own time")
    func holdsEach() async throws {
        let clock = Clock()
        let glow  = glow(clock)
        glow.isInSight = true
        let (first, second) = (hunk(), hunk())
        glow.light([first])
        await wait { !clock.waits.isEmpty }
        clock.pass()
        await wait { !clock.waits.isEmpty }
        glow.light([second])
        await wait { clock.waits.count == 2 }
        #expect(glow.lights[first.id]?.isFading == true && glow.lights[second.id]?.isFading == false)

        clock.pass()
        await wait { !clock.waits.isEmpty && glow.lights.count == 1 }
        #expect(Set(glow.lights.keys) == [second.id] && glow.lights[second.id]?.isFading == true)
        clock.pass()
        await wait { glow.isIdle }
        #expect(glow.lights.isEmpty && glow.isIdle)
    }

    @Test("What is taken back goes out at once, and the wait for it with the last of them")
    func goesOut() async throws {
        let clock = Clock()
        let glow  = glow(clock)
        glow.isInSight = true
        let hunks = [hunk(), hunk()]
        glow.light(hunks)
        await wait { !clock.waits.isEmpty }

        glow.putOut([hunks[0].id])
        #expect(Set(glow.lights.keys) == [hunks[1].id] && !glow.isIdle)
        glow.putOut([hunks[1].id])
        #expect(glow.lights.isEmpty && glow.isIdle)

        // Nothing comes of the time that passes after it.
        var changes = 0
        glow.onChange = { changes += 1 }
        clock.pass()
        await rest()
        #expect(changes == 0 && clock.waits.isEmpty)
    }

    @Test("It is gone with its document, whatever is waited for")
    func isFreed() async throws {
        let clock = Clock()
        weak var gone: HunkGlow?
        do {
            let glow = glow(clock)
            glow.isInSight = true
            glow.light([hunk()])
            await wait { !clock.waits.isEmpty }
            gone = glow
        }
        #expect(gone == nil)
        clock.pass()
        await rest()
        #expect(clock.waits.isEmpty)
    }
}
