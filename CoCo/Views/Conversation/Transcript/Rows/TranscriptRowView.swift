#if os(macOS)
import AppKit
import SwiftUI

/// TranscriptRowView draws one prepared row, block by block, and lets its
/// text be selected.
///
/// A recycled view: `configure` replaces everything it shows, including the
/// selection, which the controller owns in logical terms (`TranscriptSelection`)
/// so a view that scrolls away and comes back as another row keeps nothing of
/// the old one. A press or drag on text is handed to the controller with its
/// window location: the view that took the press may be showing another row
/// before the drag ends, so it keeps no selection state of its own. Main actor only.
///
/// Nothing here runs on its own: a link opens and a code block is copied only
/// on a click or on the controller's keyboard action, and nothing is fetched.
@MainActor
final class TranscriptRowView: NSView {

    typealias TextStack = (NSTextStorage, NSLayoutManager, NSTextContainer)

    /// A press, then either a drag that selects text from where it began, or
    /// a click that selects the bubble. A click never starts a text selection.
    enum PointerPhase {
        case press
        case dragStart
        case drag
        case click(count: Int, modifiers: NSEvent.ModifierFlags)
    }

    /// Called with a press, drag or click on the row's bubble and its window location.
    var onPointer: ((PointerPhase, NSPoint) -> Void)?

    /// Called when the row's own action runs: a tool run expands or folds.
    var onActivate: (() -> Void)?

    /// Called when a click or VoiceOver runs one of the row's actions.
    var onAction: ((RowAction) -> Void)?

    /// Asked for the row's context menu on a right or Control click, with the
    /// block and the row offset of the character under the pointer, if any.
    var onMenu: ((_ block: Int?, _ offset: Int?) -> NSMenu?)?

    /// Called when VoiceOver's Reply runs on a message row.
    var onReply: (() -> Void)?

    /// Called when the footer Copy button copies the message's full text.
    var onCopyMessage: (() -> Void)?

    /// Called when the user responds to or collapses an interactive agent bubble.
    var onInteractionAction: ((AgentInteractionAction) -> Void)?

    /// Called when an interactive bubble's live height changes (e.g. expanding the custom text field).
    var onInteractionHeightChange: ((UUID, CGFloat) -> Void)?

    /// Called when the user activates a suggested terminal recovery command beneath an error row.
    var onRunTerminalCommand: ((TerminalCommandSuggestion) -> Void)?

    /// How strongly the bubble is tinted, from 1 as a quote leads to it down to
    /// 0, where it rests; `flash()` animates it through the view's animator.
    @objc dynamic var flashAmount: CGFloat = 0 { didSet { needsDisplay = true } }

    var isFocusedRow = false { didSet { needsDisplay = true } }

    /// Whether a focused row draws its outline: the keyboard's focus is outlined, a click's is not.
    var showsFocusRing = false { didSet { if showsFocusRing != oldValue { needsDisplay = true } } }

    var isOutlined: Bool { isFocusedRow && showsFocusRing }

    /// True when the whole message is selected as a bubble: drawn lighter, and spoken as selected.
    var isBubbleSelected = false {
        didSet {
            guard isBubbleSelected != oldValue else { return }
            setAccessibilitySelected(isBubbleSelected)
            needsDisplay = true
        }
    }

    /// The action the keyboard has reached inside the focused row, outlined.
    var focusedAction: RowAction? {
        didSet {
            needsDisplay = true
            attachmentShelf?.focus(focusedAction)
        }
    }

    var row        : PreparedRow?

    /// Where the row's text is laid out, in the row's flipped coordinates; nil before a row is shown.
    var textFrame: CGRect? { row?.geometry.text }

    var style      = TranscriptStyle()
    var assistantName = ""
    var avatar     : NSImage?
    var selection: NSRange?
    var pressLocation : NSPoint?
    var didDrag       = false
    var stacks: [TextStack?] = []
    var ranges     : [NSRange] = []
    /// What the thinking blob and the human wave hear the display options through: the transcript's workspace.
    var workspace   : (any WorkspaceOpening)?
    var thinkingBlob: ThinkingBlobView?

    /// The quote's name and excerpt, laid out as `RowPreparation` measured them.
    var quoteStacks: (name: TextStack?, text: TextStack?) = (nil, nil)

    /// Each finished code block's copy capsule control, by block, which turns into a check once copied.
    var copyIcons  : [Int: NSButton] = [:]
    var copiedReset: Task<Void, Never>?

    /// A tool line's disclosure chevron, which turns to point down while the line is open.
    var chevron    : NSImageView?

    /// The pictures of each of a tool line's pictures blocks, by block.

    /// A person's message's shelf of attached files, at the top of its bubble (`AttachmentShelf`).
    var attachmentShelf: AttachmentShelfView?

    /// The pictures of the shelf's files, which the transcript gives each row (`TranscriptController.thumbnails`).
    var thumbnails: AttachmentThumbnails?

    /// The spinner in the place of a running tool line's state mark, and the wave over its words.
    var spinner       : NSProgressIndicator?
    var shimmerSummary: ShimmerTextView?

    /// One-shot Metal blur-morph overlay played when an assistant turn finishes.
    var blurMorph : MetalBlurMorphView?
    var isMorphing = false

    /// The words arriving over the row, and the first character the row leaves undrawn meanwhile.
    var reveals    : [WordReveal] = []
    var veiledFrom : Int?

    /// True while the pointer is over a tool line's summary, which then lifts like a button.
    var isHoveringLine = false { didSet { if isHoveringLine != oldValue { needsDisplay = true } } }
    var hoverArea: NSTrackingArea?

    /// The footer's time, made and measured once per row and text size rather than on every draw:
    /// formatting the date and measuring it again cost most of a row's drawing.
    var footerTime: (key: FooterTimeKey, text: NSAttributedString, size: CGSize)?

    struct FooterTimeKey: Equatable {
        let item     : TranscriptItem.ID
        let date     : Date
        let pointSize: CGFloat
    }

    override var isFlipped: Bool { true }

    /// Whether a message offers Reply in a round button beside its bubble, on its outer side, while
    /// the pointer is over the bubble or the button, while the conversation's flights ask for it.
    var showsReplyButton = false {
        didSet { if !showsReplyButton { showReply(false, animated: false) } }
    }

    var replyButton      : NSButton?
    var footerCopyButton : NSButton?
    var footerReplyButton: NSButton?
    var footerCopyReset  : Task<Void, Never>?
    var interactionHost  : NSHostingView<AgentInteractionBubbleView>?
    var errorChipsHost   : NSHostingView<ErrorRecoveryChipsView>?
}
#endif
