#if os(macOS)
import AppKit
import Testing
@testable import CoCo

/// The stages are told by hand: no event of a trackpad can be made up.
@MainActor
@Suite("Deep press")
struct DeepPressTests {

    @Test("A press is deep once, however long it lasts, and a click never is")
    func once() {
        #expect(presses([1, 1, 0].map { ($0, true) }) == [false, false, false])
        #expect(presses([1, 2, 2, 1, 2, 0].map { ($0, true) }) == [false, true, false, false, false, false])
        // Straight to the second stage, and let go of from there.
        #expect(presses([2, 0, 1, 2].map { ($0, true) }) == [true, false, false, true])
    }

    @Test("A press that began elsewhere, or went elsewhere, is not one on the name")
    func elsewhere() {
        #expect(presses([(1, false), (2, true), (0, true)]) == [false, false, false])
        #expect(presses([(1, true), (2, false), (0, false)]) == [false, false, false])
    }

    /// Whether each step of one hand on the trackpad was the deep one.
    private func presses(_ steps: [(stage: Int, isInside: Bool)]) -> [Bool] {
        var press = DeepPress()
        return steps.map { press.reaches($0.stage, isInside: $0.isInside) }
    }

    @Test("It is told where the name is in the window, and takes no click from it")
    func reader() {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let reader = DeepPressReader.Reader(frame: CGRect(x: 40, y: 20, width: 60, height: 16))
        window.contentView?.addSubview(reader)
        var presses = 0
        reader.onDeepPress = { presses += 1 }

        for stage in [1, 2, 0] { reader.take(stage: stage, at: CGPoint(x: 50, y: 28)) }
        #expect(presses == 1)
        for stage in [1, 2, 0] { reader.take(stage: stage, at: CGPoint(x: 20, y: 28)) }
        #expect(presses == 1)
        #expect(reader.hitTest(CGPoint(x: 50, y: 28)) == nil)
    }
}
#endif
