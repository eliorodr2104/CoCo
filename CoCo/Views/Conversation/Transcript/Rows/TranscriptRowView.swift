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

    /// Asked at each press, with its place in a quick series of them: true when an earlier one opened or closed a row,
    /// which this one then did again, wherever that row has moved to from under the pointer.
    var onPress: ((_ clickCount: Int) -> Bool)?

    /// Called when the row's own action runs: a tool run expands or folds.
    var onActivate: (() -> Void)?

    /// Called when words of a request's card are to be put in the message being written.
    var onAddPart: ((InteractionPart) -> Void)?

    /// Called when a click or VoiceOver runs one of the row's actions.
    var onAction: ((RowAction) -> Void)?

    /// Asked for the row's context menu on a right or Control click, with the
    /// block and the row offset of the character under the pointer, if any.
    var onMenu: ((_ block: Int?, _ offset: Int?) -> NSMenu?)?

    /// Called when the user responds to or collapses an interactive agent bubble.
    var onInteractionAction: ((AgentInteractionAction) -> Void)?

    /// Called when an interactive bubble's live height changes (e.g. expanding the custom text field).
    var onInteractionHeightChange: ((UUID, CGFloat) -> Void)?

    /// Called when the user activates a suggested terminal recovery command beneath an error row.
    var onRunTerminalCommand: ((TerminalCommandSuggestion) -> Void)?

    /// How strongly the bubble is tinted, from 1 as a quote leads to it down to
    /// 0, where it rests; `flash()` animates it through the view's animator.
    @objc dynamic var flashAmount: CGFloat = 0 { didSet { needsDisplay = true } }

    var isFocusedRow = false {
        didSet {
            needsDisplay = true
            showMessageBar()
        }
    }

    /// Whether a focused row draws its outline: the keyboard's focus is outlined, a click's is not.
    var showsFocusRing = false { didSet { if showsFocusRing != oldValue { needsDisplay = true; showMessageBar() } } }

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
            messageBar?.focus(focusedAction)
            failureActions.values.forEach { $0.focus(focusedAction) }
        }
    }

    /// The row as it was made, for a width the view may no longer have, and as it is shown in the one it has.
    var made       : PreparedRow?
    var row        : PreparedRow?

    /// Where the row's text is laid out, in the row's flipped coordinates; nil before a row is shown.
    var textFrame: CGRect? { row?.geometry.text }

    var style      = TranscriptStyle()
    /// What its words are on, where that is not the chat.
    var backdrop   : NSColor?
    var assistantName = ""
    var avatar     : NSImage?
    var selection: NSRange?
    var pressLocation : NSPoint?
    var didDrag       = false
    var stacks: [TextStack?] = []
    var ranges     : [NSRange] = []

    /// Each quote's excerpt and note, laid out as `RowPreparation` measured them.
    var quoteStacks: [(text: TextStack, note: TextStack?)] = []

    /// Each finished code block's copy capsule control, by block, which turns into a check once copied.
    var copyIcons  : [Int: ActionPill] = [:]
    var copiedReset: Task<Void, Never>?

    /// A tool line's disclosure chevron, which turns to point down while the line is open.
    var chevron    : DisclosureChevron?

    /// A person's message's shelf of attached files, at the top of its bubble (`AttachmentShelf`).
    var attachmentShelf: AttachmentShelfView?

    /// The pictures of the shelf's files, which the transcript gives each row (`TranscriptController.thumbnails`).
    var thumbnails: AttachmentThumbnails?

    /// The wave over a running tool line's words, and the sweep that turns them into others.
    var shimmerSummary: ShimmerTextView?
    var lineMorph     : MetalBlurMorphView?

    /// How far a code block's text is moved left, by block, and what the swipe under way moves.
    var codeOffsets: [Int: CGFloat] = [:]
    var swipe      : Swipe?

    enum Swipe {
        case chat
        case code(block: Int)
    }

    /// The commit under the pointer, by its block and its line there, and its light.
    var litCommit: LitCommit? { didSet { if litCommit != oldValue { lightCommit(insteadOf: oldValue) } } }
    var nodeLight: GitNodeLight?
    /// The wave over its words.
    var commitShimmer: ShimmerTextView?

    /// Where the row's links are, once asked for (`links`), and the one under the pointer.
    var placedLinks: [PlacedLink]?
    var hoveredLink: RowAction?

    /// One-shot Metal blur-morph overlay played when an assistant turn finishes.
    var blurMorph : MetalBlurMorphView?
    var isMorphing = false
    /// How many pictures were taken of the row for that, which costs the main thread each time.
    var documentCaptures = 0

    /// The light over the line that says another agent goes on, while it plays.
    var handoffSweep: HandoffSweepView?

    /// True while the pointer is over a tool line's summary, which then lifts like a button.
    var isHoveringLine = false { didSet { if isHoveringLine != oldValue { needsDisplay = true } } }
    var hoverArea: NSTrackingArea?

    /// The footer's time and how the turn ended, made and measured once per row and text size rather than on every draw:
    /// formatting the date and measuring it again cost most of a row's drawing.
    var footerWords: (key: FooterKey, time: NSAttributedString?, status: NSAttributedString?)?

    struct FooterKey: Equatable {
        let item     : TranscriptItem.ID
        let date     : Date?
        let turn     : TurnStatus?
        let pointSize: CGFloat
    }

    override var isFlipped: Bool { true }

    /// The message's buttons, made the first time the pointer or the keyboard asks for them.
    var messageBar     : MessageActionBar?
    /// What the turn left to commit, at the end of the chat's last one.
    var changesLink    : ChangesLink?
    /// Called when that is pressed, with where its words are.
    var onShowChanges  : ((_ words: @escaping () -> QuoteOrigin?) -> Void)?
    /// What can be done about each step that failed, by the block it is in.
    var failureActions : [Int: ToolFailureActions] = [:]
    /// The light that runs around a failure.
    var failureLight   : NeonEdgeView?
    /// What the message being written has already, and is not offered again.
    var heldPieces     : [MessageQuote] = []
    /// What of the row is in the hand, or on its way to the composer.
    var liftedArea     : CGRect? { didSet { if liftedArea != oldValue { needsDisplay = true } } }
    /// The icon of the line the agent is at when it thinks, which breathes.
    var pulsingIcon    : PulsingIconView?

    /// The nodes of a plan and the line through them, and one of its steps as it opens or closes.
    var planRail       : PlanRailView?
    var planFoldView   : PlanFoldView?
    var hoveredPlanStep: Int? { didSet { if hoveredPlanStep != oldValue { needsDisplay = true } } }
    /// The arrow between two models, while it comes in.
    var changeArrow    : CAShapeLayer?

    /// True while the pointer is over the row.
    var isHoveringRow = false { didSet { if isHoveringRow != oldValue { showMessageBar() } } }

    var interactionHost  : NSHostingView<InteractionCard>?
    var shownInteraction : UUID?
    /// Whether the chat is at its end as it gets another width, for a card in the row (`View.keepsToRow`).
    var isAtEnd          = false {
        didSet {
            guard isAtEnd != oldValue else { return }
            interactionHost?.rootView.isAtEnd = isAtEnd
            errorChipsHost?.rootView.isAtEnd  = isAtEnd
        }
    }
    /// How high the card says it is, until that is handed on.
    var cardHeight       : CGFloat? { didSet { tellCardHeight() } }
    /// What of the request's card can be taken, by name.
    var interactionParts : [String: InteractionPart] = [:]
    var errorChipsHost   : NSHostingView<ErrorRecoveryChipsView>?
}
#endif
