#if os(macOS)
import AppKit
import SwiftUI

/// ComposerField hosts `ComposerTextView` inside SwiftUI and forwards only committed text.
///
/// While an input method composes marked text, the binding retains the last committed string so
/// drafts never store partial compositions. External binding updates replace the text view
/// content and clear pending compositions and undo history.
struct ComposerField: NSViewRepresentable {

    @Binding
    var text: String

    /// The pieces of the chat in `text`, one for each of its marks (`PromptPieces`).
    var pieces     : Binding<[MessageQuote]> = .constant([])
    let placeholder : String
    let onSubmit    : (() -> Void)?
    var returnSends : Bool = true
    var onEscape    : (() -> Void)?
    var onPopupKey  : ((ComposerTextView.PopupKey) -> Bool)?
    var focusRequest: Int = 0
    var maximumLines: Int = ComposerScrollView.maximumLines
    var link        : Link?
    var onAttach    : (([AttachmentSource]) -> Void)?
    var onFocus     : ((Bool) -> Void)?

    @Environment(\.composerGhost)
    private var ghost

    @Environment(\.composerSelection)
    private var selection

    private var popupKeyHandler: ((ComposerTextView.PopupKey) -> Bool)? {
        guard let ghost else { return onPopupKey }

        let draftBinding  = $text
        let fallbackRelay = onPopupKey
        return { key in
            if key == .complete, draftBinding.wrappedValue.isEmpty {
                draftBinding.wrappedValue = ghost
                return true
            }
            return fallbackRelay?(key) ?? false
        }
    }

    func makeNSView(context: Context) -> ComposerScrollView {
        let view                         = link?.view ?? ComposerScrollView()
        view.lineLimit                   = maximumLines
        view.textView.delegate           = context.coordinator
        view.textView.keepsFocus         = link != nil
        // What it has already is only replaced, in the update that follows, where the draft says something else.
        context.coordinator.agreedText   = view.textView.hasMarkedText() ? text : view.textView.string
        context.coordinator.agreedPieces = view.textView.pieces
        context.coordinator.focusRequest = focusRequest
        link?.view                       = view
        return view
    }

    /// Lets a field that is kept hold on to nothing of the place it is not shown in any more.
    static func dismantleNSView(
        _ view     : ComposerScrollView,
        coordinator: Coordinator
    ) {
        // Another place has it by now.
        guard view.textView.delegate === coordinator else { return }

        view.textView.delegate   = nil
        view.textView.onSubmit   = nil
        view.textView.onEscape   = nil
        view.textView.onPopupKey = nil
        view.textView.onAttach   = nil
        view.textView.onFocus    = nil
    }

    func updateNSView(
        _ view : ComposerScrollView,
        context: Context
    ) {
        let coordinator          = context.coordinator
        let textView             = view.textView
        coordinator.field        = self
        textView.placeholder     = ghost ?? placeholder
        textView.placeholderHint = ghost == nil ? "" : "Tab"
        textView.onSubmit        = onSubmit
        textView.onEscape        = onEscape
        textView.onPopupKey      = popupKeyHandler
        textView.returnSends     = returnSends
        textView.onAttach        = onAttach
        textView.onFocus         = onFocus
        textView.setAccessibilityLabel(placeholder)

        if focusRequest != coordinator.focusRequest {
            coordinator.focusRequest = focusRequest
            let expectedSelection    = selection
            // Defer first-responder change so it does not run inside SwiftUI's update pass.
            Task { @MainActor [weak textView] in
                guard let textView else { return }

                textView.takeFocus()
                if let expectedSelection, textView.string == expectedSelection {
                    textView.selectAll(nil)
                }
            }
        }

        // A box takes more of the field than a few lines of words.
        let lines = pieces.wrappedValue.contains { !PromptPieces.isInline($0) } ? maximumLines + 8 : maximumLines
        if view.lineLimit != lines {
            view.lineLimit = lines
            view.updateHeight()
        }
        guard text != coordinator.agreedText || pieces.wrappedValue != coordinator.agreedPieces else { return }

        textView.replaceText(with: text, pieces: pieces.wrappedValue)
        coordinator.agreedText   = text
        coordinator.agreedPieces = pieces.wrappedValue
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : ComposerScrollView,
        context   : Context
    ) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }

        return CGSize(
            width : width,
            height: nsView.fittingHeight(forWidth: width)
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(field: self)
    }

    /// Coordinator relays committed text edits back into the SwiftUI binding.
    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {

        var field       : ComposerField
        var agreedText  : String = ""
        var agreedPieces: [MessageQuote] = []
        var focusRequest: Int = 0

        init(field: ComposerField) {
            self.field = field
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? ComposerTextView,
                  !textView.hasMarkedText() else {
                return
            }

            textView.dropOrphanMarks()
            agreedText   = textView.string
            agreedPieces = textView.pieces
            field.text   = agreedText
            if field.pieces.wrappedValue != agreedPieces { field.pieces.wrappedValue = agreedPieces }
        }
    }
}
#endif
