#if os(macOS)
import Testing
@testable import CoCo

@MainActor
@Suite("Run button of a code box")
struct CodeBoxRunGateTests {

    @Test("A double or triple click runs once, and a later click runs again")
    func doubleClick() {
        var gate  = CodeBoxView.RunGate()
        let start = ContinuousClock.now
        func click(_ milliseconds: Int) -> Bool {
            gate.admits(at: start + .milliseconds(milliseconds), within: .milliseconds(500))
        }
        #expect(click(0))
        #expect(!click(150))
        // Too late for the first, and still part of the same.
        #expect(!click(600))
        #expect(click(1200))
    }
}
#endif
