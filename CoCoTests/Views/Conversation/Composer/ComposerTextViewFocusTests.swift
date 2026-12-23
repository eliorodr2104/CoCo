#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@MainActor
struct ComposerTextViewFocusTests {

    @Test("The field tells when it gains and loses keyboard focus, which is what lights the composer")
    func reportsFocus() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask  : [.titled],
            backing    : .buffered,
            defer      : true
        )
        window.isReleasedWhenClosed = false
        let field = ComposerScrollView()
        window.contentView?.addSubview(field)

        var changes: [Bool] = []
        field.textView.onFocus = { changes.append($0) }
        window.makeFirstResponder(field.textView)
        window.makeFirstResponder(nil)
        #expect(changes == [true, false])
    }
}
#endif
