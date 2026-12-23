import CoreGraphics

/// Where a quote's card opens: with the quoted words where they were selected, as far as there is room.
nonisolated enum QuoteCardPlacement {

    static let maximumWidth: CGFloat = 440
    /// Clear of the composer by more than its glass reaches for.
    static let gap         : CGFloat = 16
    /// From the card's top to its first quoted line.
    static let headHeight  : CGFloat = 13

    /// The room between the top of the conversation and the composer, as wide as the composer.
    static func area(
        above composer: CGRect,
        top           : CGFloat
    ) -> CGRect {
        CGRect(
            x     : composer.minX,
            y     : top + gap,
            width : composer.width,
            height: max(composer.minY - top - 2 * gap, 0)
        )
    }

    static func width(in area: CGRect) -> CGFloat {
        min(maximumWidth, area.width)
    }

    /// `card` is where it is already, so a card that grows stays where it opened.
    static func frame(
        of size    : CGSize,
        over origin: CGRect?,
        keeping card: CGRect? = nil,
        in area    : CGRect
    ) -> CGRect {
        let size = CGSize(width: min(size.width, area.width), height: size.height)
        let wish = card?.origin ?? CGPoint(
            x: (origin?.midX ?? area.midX) - size.width / 2,
            y: (origin?.minY ?? area.maxY) - headHeight
        )
        return CGRect(
            // The top wins when there is no room for all of it, so its head stays in sight.
            origin: CGPoint(
                x: max(min(wish.x, area.maxX - size.width), area.minX).rounded(),
                y: max(min(wish.y, area.maxY - size.height), area.minY).rounded()
            ),
            size  : size
        )
    }
}
