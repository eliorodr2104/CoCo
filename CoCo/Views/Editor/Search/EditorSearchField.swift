#if os(macOS)
import AppKit
import SwiftUI

/// The field for the words to look for. It is one of AppKit's: a field of SwiftUI takes the keyboard only when its focus
/// is another one than before, and can not be told to select what is in it.
struct EditorSearchField: NSViewRepresentable {

    let search  : EditorSearch
    /// What the search has, for the field to follow it.
    let words   : String
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> Field {
        let field = Field(search)
        search.takeKeyboard = { [weak field] in field?.takeKeyboard() }
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.onSubmit = onSubmit
        field.show(words)
    }

    final class Field: NSTextField, NSTextFieldDelegate {

        var onSubmit: () -> Void = {}

        private let search: EditorSearch
        private var hasKeyboard = false

        init(_ search: EditorSearch) {
            self.search = search
            super.init(frame: .zero)
            delegate              = self
            stringValue           = search.query.words
            placeholderString     = "Find"
            font                  = .systemFont(ofSize: 12.5)
            isBordered            = false
            drawsBackground       = false
            focusRingType         = .none
            usesSingleLineMode    = true
            lineBreakMode         = .byClipping
            cell?.isScrollable    = true
            isAutomaticTextCompletionEnabled = false
            setAccessibilityLabel("Find")
            // As wide as there is room for, whatever is in it.
            setContentHuggingPriority(.defaultLow, for: .horizontal)
            setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(_ words: String) {
            if stringValue != words { stringValue = words }
        }

        /// Has what is typed next take the place of all that is in it, also when it has the keyboard already.
        func takeKeyboard() {
            guard let window else { return }

            search.wantsKeyboard = false
            show(search.query.words)
            if currentEditor() == nil { window.makeFirstResponder(self) }
            currentEditor()?.selectAll(nil)
        }

        /// It is on screen, or has its size there.
        private func arrive() {
            if window != nil, !bounds.isEmpty, search.wantsKeyboard { takeKeyboard() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { note(false) }
            arrive()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            arrive()
        }

        override func becomeFirstResponder() -> Bool {
            let accepts = super.becomeFirstResponder()
            if accepts { note(true) }
            if let editor = currentEditor() as? NSTextView {
                editor.isAutomaticSpellingCorrectionEnabled = false
                editor.isAutomaticTextReplacementEnabled    = false
                editor.isAutomaticQuoteSubstitutionEnabled  = false
                editor.isAutomaticDashSubstitutionEnabled   = false
            }
            return accepts
        }

        override func textDidEndEditing(_ notification: Notification) {
            super.textDidEndEditing(notification)
            note(currentEditor() != nil)
        }

        private func note(_ hasKeyboard: Bool) {
            guard self.hasKeyboard != hasKeyboard else { return }

            self.hasKeyboard = hasKeyboard
            search.isInWords = hasKeyboard
        }

        func controlTextDidChange(_ notification: Notification) {
            search.query.words = stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline):
                onSubmit()
            case #selector(NSResponder.cancelOperation):
                search.close()
            default:
                return false
            }
            return true
        }
    }
}
#endif
