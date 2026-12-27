#if os(macOS)
import AppKit
import CodeEditTextView
import SwiftUI

/// The cards under lines that the person and an agent both changed.
///
/// Each line has as much room under it as its card needs. The cards are not in the text view, which takes every click for
/// its own, but over it, where the numbers of the lines are too: what is there goes up and down with the text.
@MainActor
final class ConflictCards {

    private weak var document: EditorDocument?
    private let textView: CodeTextView
    private let scroll  : NSScrollView

    private var cards: [EditorConflict.ID: Card] = [:]
    /// What they were made for.
    private var place = (width: CGFloat(0), inset: CGFloat(0))
    /// Whether no line has room for one just now.
    private var isFolded = false

    init(
        _ document: EditorDocument,
        over textView: CodeTextView,
        in scroll: NSScrollView
    ) {
        self.document = document
        self.textView = textView
        self.scroll   = scroll
    }

    var isEmpty: Bool { cards.isEmpty }

    /// Whether they are as wide as the text is, and stand where it does.
    var isFitting: Bool { place == currentPlace }

    private var currentPlace: (width: CGFloat, inset: CGFloat) {
        (scroll.contentView.bounds.width, textView.textInsets.left)
    }

    /// What the line with these characters has under it.
    func room(under line: NSRange) -> CGFloat {
        guard !cards.isEmpty, !isFolded, let document else { return 0 }

        return document.conflicts.reduce(0) { sum, conflict in
            line.contains(Self.anchor(of: conflict.range)) ? sum + (cards[conflict.id]?.frame.height ?? 0) : sum
        }
    }

    /// Makes one for each conflict, as wide as the text is and as high as that takes.
    func update(_ style: EditorStyle) {
        guard let document else { return }

        let known = Set(document.conflicts.map(\.id))
        for (id, card) in cards where !known.contains(id) {
            card.removeFromSuperview()
            cards[id] = nil
        }
        place = currentPlace
        for conflict in document.conflicts {
            let content = EditorConflictCard(
                conflict: conflict,
                language: document.language,
                style   : style,
                width   : place.width,
                inset   : place.inset
            ) { [weak document] side in
                Task { await document?.resolve(conflict.id, favoring: side) }
            }
            let card = cards[conflict.id] ?? Card(rootView: content)
            if cards[conflict.id] == nil {
                cards[conflict.id] = card
                scroll.addFloatingSubview(card, for: .horizontal)
            } else {
                card.rootView = content
            }
            card.frame.size = CGSize(width: place.width, height: card.fittingSize.height.rounded(.up))
        }
    }

    /// Puts each into the room under its lines.
    func arrange() {
        guard let document, let layout = textView.layoutManager else { return }

        makeRoom()
        // More than one may be under a line.
        var ends: [Int: CGFloat] = [:]
        for conflict in document.conflicts {
            guard let card = cards[conflict.id], let line = layout.textLineForOffset(Self.anchor(of: conflict.range)) else { continue }

            // A line without any characters has no room under it. There is nothing after it then either.
            let place = ends[line.index] ?? line.yPos + (line.range.isEmpty ? line.height : Self.height(of: line.data))
            ends[line.index] = place + card.frame.height
            card.setFrameOrigin(CGPoint(x: 0, y: place - scroll.contentInsets.top))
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
        var isMade = true
        for line in textView.madeLines {
            guard abs(line.data.lineFragments.height - Self.height(of: line.data) - room(under: line.range)) > 0.01 else { continue }

            line.data.setNeedsLayout()
            isMade = false
        }
        if !isMade { textView.layoutManager.layoutLines() }
    }

    /// How high its rows are, without what is under them.
    private static func height(of line: TextLine) -> CGFloat {
        line.lineFragments.reduce(0) { $0 + $1.data.scaledHeight }
    }

    /// The character whose line has the card under it: the last one of the lines, or the one before where there are none.
    static func anchor(of range: NSRange) -> Int { max(range.upperBound - 1, 0) }

    /// The text under it has the pointer of text wherever it is in sight.
    private final class Card: NSHostingView<EditorConflictCard> {

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(visibleRect.intersection(bounds), cursor: .arrow)
        }
    }
}
#endif
