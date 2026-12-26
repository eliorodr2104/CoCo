import CoreGraphics

/// ScrollAnchor is what the reader is looking at, as a row and the distance
/// from that row's top to the viewport's top, in flipped points.
///
/// It is captured before an update and resolved after it, so rows loaded or
/// resized above the viewport move the content and not what is being read.
/// The same pair, restricted to messages, is the reading position a
/// conversation persists (`readingAnchorMessageID`, `readingOffset`).
nonisolated struct ScrollAnchor: Sendable, Equatable {

    let itemID: TranscriptItem.ID
    let offset: CGFloat

    init(itemID: TranscriptItem.ID, offset: CGFloat) {
        self.itemID = itemID
        self.offset = offset
    }

    /// The first row, among those `isEligible` accepts, whose bottom is below
    /// `visibleTop`. `frames` are in row order.
    static func capture(
        frames    : [(id: TranscriptItem.ID, frame: CGRect)],
        visibleTop: CGFloat,
        isEligible: (TranscriptItem.ID) -> Bool = { _ in true }
    ) -> ScrollAnchor? {
        guard let found = frames.first(where: { isEligible($0.id) && $0.frame.maxY > visibleTop }) else {
            return nil
        }
        return ScrollAnchor(itemID: found.id, offset: visibleTop - found.frame.minY)
    }

    /// The viewport top as the reader opens or closes a row that goes from `old` to `new`; nil when it is all above the
    /// viewport and not what they are at.
    ///
    /// The row stays where it is from its top, and one closed from far down comes into view by it. A reader at the end
    /// stays at the end, where scrolling stops, unless the row opened is higher than the viewport: then it is read from
    /// its top.
    static func visibleTop(
        toggling old: CGRect,
        to new      : CGRect,
        from top    : CGFloat,
        isAtEnd     : Bool
    ) -> CGFloat? {
        let offset = top - old.minY
        if isAtEnd { return offset <= 0 && new.height > old.height ? new.minY : .greatestFiniteMagnitude }
        guard old.maxY > top else { return nil }

        return new.minY + (offset < new.height ? offset : 0)
    }

    /// The viewport top that puts the row back where it was, or nil when the
    /// row is gone. An offset deeper than the row now is, after a reflow,
    /// stops at the row's end.
    func visibleTop(in frames: [TranscriptItem.ID: CGRect]) -> CGFloat? {
        guard let frame = frames[itemID] else { return nil }
        return frame.minY + min(offset, frame.height)
    }
}
