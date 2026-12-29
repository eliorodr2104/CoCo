#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI

/// The cards under some lines: what there is to choose where the person and an agent both changed them, the way back from
/// what an agent did, and what was said of them.
///
/// Each line has as much room under it as its cards need. The cards are not in the text view, which takes every click for
/// its own, but over it, where the numbers of the lines are too: what is there goes up and down with the text.
@MainActor
final class LineCards {

    /// So many are made at a time. One takes some 4 ms, and an agent can change all that is in sight at once.
    private static let batch = 2

    /// Hears that a card has another height by itself, for all that goes with the lines to be where they are now.
    var onHeight: () -> Void = {}

    /// Whether an edge that gives them another width is being pulled. They are only as they are to be once it is let go.
    var isPulled = false

    private weak var document: EditorDocument?
    private let textView: CodeTextView
    private let scroll  : NSScrollView
    private let color   : (ModelProvider?) -> NSColor

    private var cards  : [UUID: NSView] = [:]
    /// Of all there are, those out of sight too, which may not be made yet.
    private var heights: [UUID: CGFloat] = [:]
    private var style  : EditorStyle
    /// What they were made for.
    private var place = (width: CGFloat(0), inset: CGFloat(0), isPulled: false)
    /// Whether no line has room for one just now.
    private var isFolded = false

    init(
        _ document   : EditorDocument,
        over textView: CodeTextView,
        in scroll    : NSScrollView,
        style        : EditorStyle,
        color        : @escaping (ModelProvider?) -> NSColor
    ) {
        self.document = document
        self.textView = textView
        self.scroll   = scroll
        self.style    = style
        self.color    = color
    }

    var isEmpty: Bool { heights.isEmpty }

    /// Whether they are those of the document, as wide as the text is, and stand where it does.
    var isFitting: Bool { place == currentPlace && Set(heights.keys) == known }

    private var currentPlace: (width: CGFloat, inset: CGFloat, isPulled: Bool) {
        (scroll.contentView.bounds.width, textView.textInsets.left, isPulled)
    }

    private var known: Set<UUID> {
        guard let document else { return [] }

        return Set(document.conflicts.map(\.id) + document.offered.map(\.id) + document.placedComments.map(\.comment.id))
    }

    /// The characters each is under, in the order they stand where several are under a line.
    private var anchored: [(id: UUID, range: NSRange)] {
        guard let document else { return [] }

        return document.conflicts.map { ($0.id, $0.range) }
            + document.hunks.map { ($0.id, $0.range) }
            + document.placedComments.map { ($0.comment.id, $0.range) }
    }

    /// What the line with these characters has under it.
    func room(under line: NSRange) -> CGFloat {
        isEmpty || isFolded ? 0 : room(under: line, among: anchored)
    }

    private func room(under line: NSRange, among cards: [(id: UUID, range: NSRange)]) -> CGFloat {
        cards.reduce(0) { sum, card in
            line.contains(Self.anchor(of: card.range)) ? sum + (heights[card.id] ?? 0) : sum
        }
    }

    /// Has one for each thing there is to say, as wide as the text is and as high as that takes.
    func update(_ style: EditorStyle) {
        guard let document else { return }

        let known = known
        for (id, card) in cards where !known.contains(id) {
            card.removeFromSuperview()
            cards[id] = nil
        }
        heights    = heights.filter { known.contains($0.key) }
        place      = currentPlace
        self.style = style
        for conflict in document.conflicts {
            let card = show(
                EditorConflictCard(
                    conflict: conflict,
                    language: document.language,
                    style   : style,
                    width   : place.width,
                    inset   : place.inset
                ) { [weak document] side in
                    Task { await document?.resolve(conflict.id, favoring: side) }
                },
                as: conflict.id
            )
            card.frame.size = CGSize(width: place.width, height: card.fittingSize.height.rounded(.up))
            heights[conflict.id] = card.frame.height
        }
        for hunk in document.offered {
            heights[hunk.id] = EditorHunkCard.height
            if cards[hunk.id] != nil { show(hunk) }
        }
        for (comment, _) in document.placedComments { show(comment, in: document) }
    }

    /// Puts each into the room under its lines, and makes those that come into sight.
    func arrange() {
        guard let document, let layout = textView.layoutManager else { return }

        makeRoom()
        // More than one may be under a line.
        var ends : [Int: CGFloat] = [:]
        let sight = textView.visibleRect.insetBy(dx: 0, dy: -layout.verticalLayoutPadding)
        let hunks = Dictionary(uniqueKeysWithValues: document.hunks.map { ($0.id, $0) })
        var missing = 0
        for (id, range) in anchored {
            guard let height = heights[id], let line = layout.textLineForOffset(Self.anchor(of: range)) else { continue }

            // A line without any characters has no room under it. There is nothing after it then either.
            let place = ends[line.index] ?? line.yPos + (line.range.isEmpty ? line.height : CodeTextView.height(of: line.data))
            ends[line.index] = place + height
            if cards[id] == nil, let hunk = hunks[id], place < sight.maxY, place + height > sight.minY {
                missing += 1
                if missing <= Self.batch { show(hunk) }
            }
            cards[id]?.setFrameOrigin(CGPoint(x: 0, y: place - scroll.contentInsets.top))
        }
        noteSight()
        guard missing > Self.batch else { return }

        // The others come with the next frames. There is room for them already.
        Task { [weak self] in self?.scroll.superview?.needsLayout = true }
    }

    /// Tells the comments whose cards can be seen: in a window that is, and where the text is scrolled to.
    func noteSight() {
        guard let document, !cards.isEmpty else { return }

        // The text is asked, and not they: as it is scrolled, they follow only after this is told.
        let isShown = scroll.window?.occlusionState.contains(.visible) == true
        let sight   = isShown ? textView.visibleRect.offsetBy(dx: 0, dy: -scroll.contentInsets.top) : .null
        for (comment, _) in document.placedComments {
            let isInSight = cards[comment.id]?.frame.intersects(sight) == true
            if comment.isInSight != isInSight { comment.isInSight = isInSight }
        }
    }

    /// Lets the text be as if there were none.
    func fold(_ act: () -> Void) {
        isFolded = true
        makeRoom()
        act()
        isFolded = false
        makeRoom()
    }

    /// Lays out again the lines that have other room under them than they are to have: cards come and go, and once the last
    /// of its lines is deleted, one is under the line before.
    private func makeRoom() {
        let anchored = isFolded ? [] : anchored
        var isMade   = true
        for line in textView.madeLines {
            let room = room(under: line.range, among: anchored)
            guard abs(line.data.lineFragments.height - CodeTextView.height(of: line.data) - room) > 0.01 else { continue }

            line.data.setNeedsLayout()
            isMade = false
        }
        if !isMade { textView.layoutManager.layoutLines() }
    }

    private func show(_ hunk: EditorHunk) {
        let card = show(
            EditorHunkCard(
                hunk  : hunk,
                style : style,
                width : place.width,
                inset : place.inset,
                color : Color(nsColor: color(hunk.provider)),
                onUndo: { [weak document] in Task { await document?.undo(hunk.id) } },
                onKeep: { [weak document] in document?.keep(hunk.id) }
            ),
            as: hunk.id
        )
        card.frame.size = CGSize(width: place.width, height: EditorHunkCard.height)
    }

    private func show(_ comment: CodeComment, in document: EditorDocument) {
        guard let comments = document.comments else { return }

        let boxWidth = EditorCommentCard.boxWidth(in: place.width, inset: place.inset)
        let made     = cards[comment.id] as? Card<EditorCommentCard>
        if place.isPulled, let made {
            // It says how high it is as it is laid out. To ask it here as well would lay it out twice at each step.
            made.frame.size.width = place.width
            let shown = made.rootView
            // The widest there is stays as it is: only its ground goes on to the edge.
            if shown.boxWidth == boxWidth, shown.inset == place.inset, shown.style == style, shown.isPulled { return }
        }
        let card = show(
            EditorCommentCard(
                comment : comment,
                comments: comments,
                style   : style,
                boxWidth: boxWidth,
                inset   : place.inset,
                isPulled: place.isPulled,
                onLeave : { [weak document] in document?.leaveComment(isSaid: $0) },
                onHeight: { [weak self] in self?.note($0, of: comment.id) }
            ),
            as: comment.id
        )
        guard !place.isPulled || made == nil else { return }

        card.frame.size = CGSize(width: place.width, height: card.fittingSize.height.rounded(.up))
        heights[comment.id] = card.frame.height
    }

    /// A card came to be higher or lower by itself, as what is written or answered in it goes on. It has that height and that
    /// room at once: were it drawn before, all that is in it would be out of its place for as long.
    private func note(_ height: CGFloat, of id: UUID) {
        let height = height.rounded(.up)
        guard let card = cards[id], let known = heights[id], known != height else { return }

        card.frame.size.height = height
        heights[id] = height
        onHeight()
    }

    /// The comment that has a view in its card.
    func comment(with view: NSView) -> UUID? {
        cards.first { $0.value is Card<EditorCommentCard> && view.isDescendant(of: $0.value) }?.key
    }

    /// Whether a word is being composed in the card of a comment. Nobody is told of that before it is done.
    func isComposing(in id: UUID) -> Bool {
        func isComposing(_ view: NSView) -> Bool {
            (view as? NSTextView)?.hasMarkedText() == true || view.subviews.contains(where: isComposing)
        }
        return cards[id].map(isComposing) == true
    }

    /// The card that has this in it, made if there is none.
    @discardableResult
    private func show<Content: View>(_ content: Content, as id: UUID) -> NSView {
        if let card = cards[id] as? Card<Content> {
            card.rootView = content
            return card
        }

        let card = Card(rootView: content)
        // One can have more in it than there is room for yet.
        card.clipsToBounds = true
        cards[id] = card
        scroll.addFloatingSubview(card, for: .horizontal)
        return card
    }

    /// The character whose line has the card under it: the last one of the lines, or the one before where there are none.
    static func anchor(of range: NSRange) -> Int { max(range.upperBound - 1, 0) }

    /// The text under it has the pointer of text wherever it is in sight.
    private final class Card<Content: View>: NSHostingView<Content> {

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(visibleRect.intersection(bounds), cursor: .arrow)
        }
    }
}
#endif
