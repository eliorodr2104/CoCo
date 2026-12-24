#if os(macOS)
import SwiftUI

/// ComposerBar configures a `ComposerBox` with its field, strips, keyboard routing, and action buttons.
///
/// The bar grows upward with its text up to `maximumLines`. Callers overlay it on the transcript and
/// pass its measured height as the transcript's bottom inset so the latest message stays clear.
struct ComposerBar: View {

    nonisolated static let circleSide : CGFloat = 28
    static let releaseSide            : CGFloat = 28
    static let maximumLines           : Int = 8
    static let releaseSymbol          : String = "rectangle.portrait.and.arrow.right"
    static let stripAnimation         : Animation = .spring(
        response       : 0.28,
        dampingFraction: 0.9
    )

    @Binding
    private var draft: String

    private let recipient  : String
    private let canAnswer  : Bool
    private let isAnswering: Bool
    private let onSend     : () -> Void
    private let onStop     : () -> Void
    private let onRelease  : (() -> Void)?

    private var stripView      : AnyView?
    private var onEscapeAction : (() -> Void)?
    private var popupKeyHandler: ((ComposerTextView.PopupKey) -> Bool)?
    private var focusCount     : Int = 0
    private var fieldLink      : ComposerField.Link?
    private var returnSends    : Bool = true
    private var queuesDuringRun: Bool = false
    private var attachHandler  : (([AttachmentSource]) -> Void)?
    private var attachedCount  : Int = 0
    private var hasNotes       : Bool = false
    private var pieces         : Binding<[MessageQuote]> = .constant([])
    private var steerAction    : (() -> Void)?
    private var focusAction    : ((Bool) -> Void)?

    var fileChooser: (() -> Void)?
    var boxControls: ComposerBox.Controls = ComposerBox.Controls()

    init(
        draft      : Binding<String>,
        recipient  : String,
        canAnswer  : Bool,
        isAnswering: Bool,
        send       : @escaping () -> Void,
        stop       : @escaping () -> Void,
        release    : (() -> Void)? = nil
    ) {
        _draft           = draft
        self.recipient   = recipient
        self.canAnswer   = canAnswer
        self.isAnswering = isAnswering
        self.onSend      = send
        self.onStop      = stop
        self.onRelease   = release
    }

    var canSend: Bool {
        canAnswer && !isAnswering && hasContent && !boxControls.isTakingIn
    }

    var canQueue: Bool {
        queuesDuringRun && canAnswer && isAnswering && hasContent && !boxControls.isTakingIn
    }

    var canSteer: Bool {
        steerAction != nil && canQueue && attachedCount == 0
    }

    var placeholder: String {
        canAnswer
            ? "Message \(recipient)"
            : "Choose a model before messaging \(recipient)."
    }

    private var hasText: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasContent: Bool {
        hasText || attachedCount > 0 || hasNotes
    }

    var body: some View {
        ComposerBox(
            controls: boxControls,
            strip   : stripView,
            attach  : fileChooser,
            field   : field,
            actions : AnyView(actionButtons)
        )
    }

    private var field: ComposerField {
        ComposerField(
            text        : $draft,
            pieces      : pieces,
            placeholder : placeholder,
            onSubmit    : canSend || canQueue ? onSend : nil,
            returnSends : returnSends,
            onEscape    : onEscapeAction,
            onPopupKey  : popupKeyHandler,
            focusRequest: focusCount,
            maximumLines: Self.maximumLines,
            link        : fieldLink,
            onAttach    : attachHandler,
            onFocus     : focusAction
        )
    }

    private var actionButtons: some View {
        ComposerActionButtons(
            recipient  : recipient,
            isAnswering: isAnswering,
            canSend    : canSend,
            canQueue   : canQueue,
            canSteer   : canSteer,
            onSend     : onSend,
            onStop     : onStop,
            onRelease  : onRelease,
            onSteer    : steerAction
        )
    }

    /// Configures whether Return sends immediately or inserts a new line with Command-Return sending.
    func sendsOnReturn(_ sends: Bool) -> ComposerBar {
        var copy         = self
        copy.returnSends = sends
        return copy
    }

    /// Places stacked strip views above the rounded box.
    func strip(@ViewBuilder _ content: () -> some View) -> ComposerBar {
        var copy       = self
        copy.stripView = AnyView(content())
        return copy
    }

    /// Allows drafts submitted while a turn is running to be routed to `send` for queueing.
    func queuesWhileAnswering(_ queues: Bool) -> ComposerBar {
        var copy             = self
        copy.queuesDuringRun = queues
        return copy
    }

    /// Shows the Steer button beside Stop when text-only input can join the running turn.
    func steers(_ action: (() -> Void)?) -> ComposerBar {
        var copy         = self
        copy.steerAction = action
        return copy
    }

    /// Enables pasting and dropping attachments into the text field.
    func attaches(
        _ handler: (([AttachmentSource]) -> Void)?,
        count    : Int
    ) -> ComposerBar {
        var copy           = self
        copy.attachHandler = handler
        copy.attachedCount = handler == nil ? 0 : count
        return copy
    }

    /// The pieces of the chat that stand among the draft's words.
    func pieces(_ pieces: Binding<[MessageQuote]>) -> ComposerBar {
        var copy    = self
        copy.pieces = pieces
        return copy
    }

    /// Lets a draft go with nothing but what its quotes say.
    func carriesNotes(_ carries: Bool) -> ComposerBar {
        var copy      = self
        copy.hasNotes = carries
        return copy
    }

    /// Sets the Escape handler run when no input method composition or popup consumes the key.
    func onEscape(_ action: (() -> Void)?) -> ComposerBar {
        var copy            = self
        copy.onEscapeAction = action
        return copy
    }

    /// Offers navigation and confirmation keys to an active popup before the text view handles them.
    func popupKeys(_ handler: ((ComposerTextView.PopupKey) -> Bool)?) -> ComposerBar {
        var copy             = self
        copy.popupKeyHandler = handler
        return copy
    }

    /// Requests keyboard focus in the field whenever `request` changes.
    func focusRequest(_ request: Int) -> ComposerBar {
        var copy        = self
        copy.focusCount = request
        return copy
    }

    /// Tells when the field gains or loses keyboard focus.
    func onFocus(_ action: @escaping (Bool) -> Void) -> ComposerBar {
        var copy         = self
        copy.focusAction = action
        return copy
    }

    /// Exposes the hosted `ComposerScrollView` to external layout readers.
    func fieldLink(_ link: ComposerField.Link?) -> ComposerBar {
        var copy       = self
        copy.fieldLink = link
        return copy
    }
}
#endif
