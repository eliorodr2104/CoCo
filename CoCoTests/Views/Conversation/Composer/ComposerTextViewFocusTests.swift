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

    @Test("Asked for the keyboard before it is in a window, the field takes it on getting there, and once")
    func takesFocusOnArrival() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask  : [.titled],
            backing    : .buffered,
            defer      : true
        )
        window.isReleasedWhenClosed = false
        let field = ComposerScrollView()
        field.textView.takeFocus()
        window.contentView?.addSubview(field)
        #expect(window.firstResponder === field.textView)

        field.removeFromSuperview()
        window.makeFirstResponder(nil)
        window.contentView?.addSubview(field)
        #expect(window.firstResponder !== field.textView)
    }

    @Test("Return hands the text over, but only ends the word an input method is in the middle of")
    func returnRespectsInputMethods() {
        let view = ComposerScrollView().textView
        var submits = 0
        view.onSubmit = { submits += 1 }
        view.setMarkedText(
            "にほん",
            selectedRange   : NSRange(location: 3, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        view.insertNewline(nil)
        #expect(submits == 0)
        #expect(!view.hasMarkedText())
        #expect(view.string == "にほん")
        view.insertNewline(nil)
        #expect(submits == 1)
        #expect(view.string == "にほん")
    }
}
#endif
