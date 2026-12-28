#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Owns one conversation's AppKit transcript: the sliding `TranscriptWindow`, prepared rows,
/// recycled `NSCollectionView`, keyboard/bubble/text selection, scroll anchoring and live refresh coalescing.
@MainActor
@Observable
final class TranscriptController: NSObject {

    let workspace: any WorkspaceOpening

    enum NewActivity: Sendable, Equatable {
        case messages
        /// The person's own message, sent while they read further up.
        case sent
        case statusChanges
    }

    struct ScrollPill: Sendable, Equatable {
        let title      : String
        let isAccent   : Bool
        let newMessages: Int
    }

    @ObservationIgnored
    let view: NSView

    var isEmpty = true

    /// Observable state for an external SwiftUI pill rendered inside the composer's glass container.
    var scrollPill: ScrollPill?

    /// When true, `indicatorPill` stays hidden so a SwiftUI host can render `scrollPill` instead.
    @ObservationIgnored
    var usesExternalScrollPill: Bool = false {
        didSet {
            showIndicator()
        }
    }

    var newActivity: NewActivity? {
        didSet {
            if newActivity == nil { newMessageCount = 0 }
            showIndicator()
        }
    }

    var newMessageCount = 0

    var bottomInset: CGFloat = 0 {
        didSet {
            guard bottomInset != oldValue else { return }
            let before = scrollView.contentView.bounds.minY
            applyInsets(previousTop: topInset)
            glide(from: before)
        }
    }

    var topInset: CGFloat = 0 {
        didSet { if topInset != oldValue { applyInsets(previousTop: oldValue) } }
    }

    var problem: String?
    var runningTurn: RunningTurn?
    var runningStep: String? { runningTurn?.step }
    var shownConversationID: UUID?

    @ObservationIgnored
    var onReadingPositionChange: ((UUID?, Double) -> Void)?

    @ObservationIgnored
    var onReply: ((MessageQuote) -> Void)?

    /// Selected words to quote, and where they are drawn.
    @ObservationIgnored
    var onQuote: ((MessageQuote, QuoteOrigin?) -> Void)?

    /// The selection a card for a quote is growing out of, not drawn meanwhile.
    @ObservationIgnored
    var liftedSelection: TranscriptSelection?

    @ObservationIgnored
    var onOpenAppLink: ((String) -> Bool)?

    /// Shows a file an agent links to, on a line and a column counted from 1. False leaves it to its own app.
    @ObservationIgnored
    var onOpenFile: ((_ file: URL, _ line: Int?, _ column: Int?) -> Bool)?

    /// Shows the lines a comment is on.
    @ObservationIgnored
    var onOpenComment: ((MessageQuote) -> Void)?

    /// The folder the files an agent names without one are in.
    @ObservationIgnored
    var workingDirectory: (() -> URL?)?

    /// Reads the latest commits of the repository a folder is in.
    @ObservationIgnored
    var gitHistory: ((URL) async -> GitHistory?)?

    @ObservationIgnored
    var attachmentsFolder: ((UUID) -> URL)?

    @ObservationIgnored
    var thumbnails: AttachmentThumbnails?

    @ObservationIgnored
    var onOpenAttachment: ((AttachmentShelf.Tile) -> Void)?

    @ObservationIgnored
    var onInteractionAction: ((AgentInteractionAction) -> Void)?

    /// Asks again what led to a message, or what it says when it is the person's.
    @ObservationIgnored
    var onReplay: ((UUID) -> Void)?

    /// Opens a new chat that goes on from a message.
    @ObservationIgnored
    var onFork: ((UUID) -> Void)?

    /// Carries pieces of the chat into the composer.
    @ObservationIgnored
    var pieceFlight: PieceFlight? {
        didSet {
            pieceGrip = pieceFlight.map(PieceGrip.init)
            pieceGrip?.find = { [weak self] event in self?.piece(under: event) }
        }
    }

    @ObservationIgnored
    private var pieceGrip: PieceGrip?

    /// What is not committed in the chat's project, said at the end of its last turn.
    @ObservationIgnored
    var uncommitted: GitSummary? {
        didSet { if uncommitted != oldValue { placeChanges() } }
    }

    /// Opens the changes over the composer, from the words that were pressed.
    @ObservationIgnored
    var onShowChanges: ((_ words: @escaping () -> QuoteOrigin?) -> Void)?

    /// Told what the last turn left broken, or nil, each time the end of the chat is read.
    @ObservationIgnored
    var onOpenFailure: ((MessageQuote?) -> Void)?

    /// Failures from before this are history, not news.
    @ObservationIgnored
    var failuresSince = Date.now

    /// What the message being written quotes already, so that it is not offered again.
    @ObservationIgnored
    var heldPieces: [MessageQuote] = [] {
        didSet {
            // Only the rows a piece came from or went back to have anything to show of it.
            let moved = Set(heldPieces).symmetricDifference(oldValue).map(\.messageID)
            guard !moved.isEmpty else { return }

            reconfigureVisible(Set(rows.map(\.item.id)).intersection(moved.flatMap { [.message($0), .toolRun($0)] }))
        }
    }

    @ObservationIgnored
    var onRunTerminalCommand: ((TerminalCommandSuggestion) -> Void)?

    var style: TranscriptStyle {
        didSet { if style != oldValue { enqueue { await self.relayout() } } }
    }

    /// The scroller shows itself as it comes on screen, and the collection view brings back one that was
    /// taken away, so it is made invisible while a picture is taken of the transcript.
    @ObservationIgnored var hidesScroller = false {
        didSet { if hidesScroller != oldValue { scrollView.verticalScroller?.alphaValue = hidesScroller ? 0 : 1 } }
    }
    /// Opened at its end before it was on screen, as behind onboarding: it goes there again once it has a size.
    @ObservationIgnored var opensAtEnd = false

    @ObservationIgnored var reloadCount = 0
    @ObservationIgnored var lastUpdate: TranscriptUpdate?
    @ObservationIgnored var viewUpdateCount = 0

    @ObservationIgnored var presentsMenu: (NSMenu, CGPoint, NSView) -> Void = { menu, point, view in
        menu.popUp(positioning: nil, at: point, in: view)
    }

    @ObservationIgnored var reducesMotion: () -> Bool = { MotionPreferences.reducesMotion }

    @ObservationIgnored let source: any ConversationWindowSource
    @ObservationIgnored let pipeline: any MessageContentPipeline
    @ObservationIgnored let pasteboard: NSPasteboard
    @ObservationIgnored let scrollView = NSScrollView()
    @ObservationIgnored let collectionView = TranscriptCollectionView()
    @ObservationIgnored let layout = TranscriptLayout()
    @ObservationIgnored let indicator = NSButton()
    /// The Liquid Glass capsule the indicator sits on, so it reads over any row.
    @ObservationIgnored let indicatorPill: NSView
    /// The pill's width, its label's with room either side, so the whole capsule takes the click.
    @ObservationIgnored var indicatorWidth: NSLayoutConstraint?
    @ObservationIgnored var indicatorBottom: NSLayoutConstraint?
    @ObservationIgnored var shownViewportHeight: CGFloat = 0
    /// Whether the reader is far enough above the end for the indicator to offer the way back.
    @ObservationIgnored var isAwayFromEnd = false
    /// Suppresses re-showing the scroll pill while an animated scroll-to-bottom is running.
    @ObservationIgnored var isScrollingToBottom = false

    @ObservationIgnored var conversationID: UUID?
    /// Counts the chats opened. One opens with its lines closed, whatever was read for the last.
    @ObservationIgnored var openGeneration = 0 {
        didSet { forgetHistories() }
    }
    @ObservationIgnored var hasShownConversation = false
    @ObservationIgnored var closingGeneration: Int?
    @ObservationIgnored var window: TranscriptWindow?
    @ObservationIgnored var rows: [PreparedRow] = []
    @ObservationIgnored var expanded: Set<TranscriptItem.ID> = []
    /// What the open Git steps are drawn with, nil for one that has nothing to draw.
    @ObservationIgnored var graphs: [StepKey: GitGraph?] = [:]
    /// The steps whose history is being read, each with the only read it still takes.
    @ObservationIgnored var readingHistories: [StepKey: HistoryRead] = [:]
    /// Goes up as a line is opened or closed, a chat is opened, or histories begin to be read.
    @ObservationIgnored var historyGeneration = 0
    /// The row the last click opened or closed, which the next one of a quick series does again.
    @ObservationIgnored var lastToggled: TranscriptItem.ID?
    @ObservationIgnored var cache = LayoutMeasurementCache()
    @ObservationIgnored var interactionSizeCache: [InteractionSizeKey: CGSize] = [:]
    @ObservationIgnored var errorSuggestionSizeCache: [ErrorSuggestionSizeKey: CGSize] = [:]
    @ObservationIgnored var interactionHeightOverrides: [UUID: CGFloat] = [:]
    /// What measures the cards in sight as the width moves, and nil in any other update: making one takes fifty times as
    /// long as asking it for another width, and one that saw a card answered would still be animating that.
    @ObservationIgnored var cardHosts: [TranscriptItem.ID: NSHostingView<AnyView>]?
    @ObservationIgnored var preparedWidth: CGFloat = 0
    @ObservationIgnored var assistantName = "CoCo"
    @ObservationIgnored var avatar: NSImage?
    @ObservationIgnored var textSelection: TranscriptSelection?
    @ObservationIgnored var bubbleSelection: Set<UUID> = []
    @ObservationIgnored var bubbleAnchor: UUID?
    @ObservationIgnored var bubbleBase: Set<UUID> = []
    @ObservationIgnored var focusedAction: (id: TranscriptItem.ID, action: RowAction)?
    @ObservationIgnored var chain: Task<Void, Never>?
    @ObservationIgnored var flush: Task<Void, Never>?
    @ObservationIgnored var cadence = FlushCadence()
    @ObservationIgnored var isApplying = false
    @ObservationIgnored var isPaging = false
    @ObservationIgnored var restingReport: Task<Void, Never>?
    @ObservationIgnored var unsentCheck: Task<Void, Never>?
    @ObservationIgnored var observers: [any NSObjectProtocol] = []
    @ObservationIgnored var resizeRelayout: Task<Void, Never>?
    /// Makes the rows out of sight for a width once it rests.
    @ObservationIgnored var resizeRest: Task<Void, Never>?
    @ObservationIgnored var showsFocusRing = false
    @ObservationIgnored var heldMessages: Set<UUID> = []
    /// Whether the next message of the person's that arrives is held for its flight (`holdNextSent()`).
    @ObservationIgnored var holdsNextSent = false
    /// Receives each held message's bubble frame, in SwiftUI's global space, and a
    /// picture of that bubble, whenever its row is laid out or moves.
    @ObservationIgnored var onHeldBubble: ((UUID, CGRect, NSImage) -> Void)?
    @ObservationIgnored var arrivalsSettle: CFTimeInterval = 0

    init(
        source: any ConversationWindowSource,
        workspace: any WorkspaceOpening,
        pipeline: any MessageContentPipeline = MarkdownContent(),
        style: TranscriptStyle = TranscriptStyle(),
        pasteboard: NSPasteboard = .general
    ) {
        self.source = source
        self.workspace = workspace
        self.pipeline = pipeline
        self.style = style
        self.pasteboard = pasteboard
        self.indicatorPill = Self.makeGlass(radius: Self.indicatorHeight / 2)
        self.view = NSView()
        super.init()
        assemble()
    }

    /// Glass for something small that floats over the rows, or what stands in for it.
    static func makeGlass(radius: CGFloat) -> NSView {
        if #available(macOS 26.0, *), !MotionPreferences.reducesTransparency {
            let glass          = NSGlassEffectView()
            glass.style        = .regular
            glass.cornerRadius = radius
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = true
            }
            return glass
        }
        let fallback                  = NSVisualEffectView()
        fallback.material             = .menu
        fallback.blendingMode         = .withinWindow
        fallback.state                = .active
        fallback.wantsLayer           = true
        fallback.layer?.cornerRadius  = radius
        fallback.layer?.cornerCurve   = .continuous
        fallback.layer?.masksToBounds = true
        fallback.layer?.borderWidth   = 0.5
        fallback.layer?.borderColor   = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
        return fallback
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}

nonisolated final class MenuAction {
    let run: @MainActor () -> Void
    init(run: @escaping @MainActor () -> Void) { self.run = run }
}

nonisolated struct InteractionSizeKey: Sendable, Hashable {
    let interaction: AgentInteraction
    let style      : TranscriptStyle
    let width      : Int
}

extension TranscriptController: NSCollectionViewDataSource, NSCollectionViewDelegate {

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        rows.count
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: TranscriptCell.identifier, for: indexPath)
        if let cell = item as? TranscriptCell, rows.indices.contains(indexPath.item) {
            configure(cell, at: indexPath.item)
        }
        return item
    }
}
#endif
