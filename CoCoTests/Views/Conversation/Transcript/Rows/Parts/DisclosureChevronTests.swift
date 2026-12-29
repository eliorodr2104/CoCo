#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
@Suite("The chevron of a line that opens")
struct DisclosureChevronTests {

    /// One in a window, whose layers then move.
    private func chevron() -> (DisclosureChevron, NSWindow) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let chevron = DisclosureChevron(frame: NSRect(x: 10, y: 10, width: 12, height: 12))
        window.contentView?.addSubview(chevron)
        return (chevron, window)
    }

    @Test("Turned back partway, it goes from the angle it is seen at, with no jump")
    func turnsBack() async throws {
        let (chevron, window) = chevron()
        defer { window.close() }
        chevron.show(isOpen: false, animated: false)

        for isOpen in [true, false, true, false, true] {
            chevron.show(isOpen: isOpen, animated: true)
            #expect(chevron.angle == (isOpen ? -.pi / 2 : 0))
            try await Task.sleep(for: .milliseconds(60))

            let seen = chevron.seenAngle
            chevron.show(isOpen: !isOpen, animated: true)
            let from = try #require(chevron.turn?.fromValue as? CGFloat)
            #expect(abs(from - seen) < 0.35)
            #expect(from <= 0 && from >= -.pi / 2)
            chevron.show(isOpen: isOpen, animated: true)
        }
    }

    @Test("Told again what it shows already, it goes on turning")
    func goesOn() throws {
        let (chevron, window) = chevron()
        defer { window.close() }
        chevron.show(isOpen: false, animated: false)
        #expect(chevron.turn == nil)

        chevron.show(isOpen: true, animated: true)
        let turn = try #require(chevron.turn)
        chevron.show(isOpen: true, animated: true)
        #expect(chevron.turn === turn)
    }

    @Test("Shown for another row it points there at once, whatever it was doing")
    func atOnce() {
        let (chevron, window) = chevron()
        defer { window.close() }
        chevron.show(isOpen: true, animated: true)
        chevron.show(isOpen: false, animated: false)
        #expect(chevron.turn == nil && chevron.angle == 0 && chevron.seenAngle == 0)
    }

    /// The chat goes from one place in the window to another, with every row in it.
    @Test("Its picture is drawn once for each look, and not again in another place")
    func keepsItsPicture() throws {
        let (chevron, window) = chevron()
        defer { window.close() }
        func picture() throws -> AnyObject { try #require(chevron.layer?.sublayers?.first?.contents as AnyObject?) }
        window.appearance = NSAppearance(named: .aqua)
        let light = try picture()

        let place = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
        window.contentView?.addSubview(place)
        chevron.removeFromSuperview()
        place.addSubview(chevron)
        #expect(try picture() === light)

        window.appearance = NSAppearance(named: .darkAqua)
        #expect(try picture() !== light)
    }

    @Test("A press on it goes to the row")
    func leavesThePress() {
        let (chevron, window) = chevron()
        defer { window.close() }
        #expect(window.contentView?.hitTest(NSPoint(x: 16, y: 16)) !== chevron)
    }
}
#endif
