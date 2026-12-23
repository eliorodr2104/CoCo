#if os(macOS)
import CoreGraphics

/// How far the composer's glass has risen over one stretch of its top edge: flat, a low swelling
/// under the pointer, or a whole panel.
nonisolated struct ComposerBulge: Equatable, Sendable {

    static let bud = CGSize(width: 110, height: 10)

    /// The stretch it covers, from the box's leading edge.
    var left  : CGFloat = 0
    var right : CGFloat = 0
    /// How high it stands over the edge.
    var height: CGFloat = 0
    var round : CGFloat = 0

    var isFlat: Bool {
        height < 0.05
    }

    /// The still edge a panel comes out of and goes back into.
    static func rest(at centre: CGFloat) -> ComposerBulge {
        ComposerBulge(left: centre - 40, right: centre + 40, height: 0, round: 40)
    }

    /// The edge swelling just before it gives way.
    static func swelling(at centre: CGFloat) -> ComposerBulge {
        ComposerBulge(
            left  : centre - bud.width / 2,
            right : centre + bud.width / 2,
            height: bud.height,
            round : bud.width / 2
        )
    }

    /// A panel of `size` over `centre`, kept inside a box `width` wide and level with its side when
    /// less than a whole fillet would fit between the two.
    static func panel(
        _ size   : CGSize,
        at centre: CGFloat,
        in width : CGFloat
    ) -> ComposerBulge {
        let width = max(width, 0)
        let span  = min(size.width, width)
        let room  = ComposerBodyShape.cornerRadius + ComposerBodyShape.fillet
        var left  = min(max(centre - span / 2, 0), width - span)
        if left < room {
            left = 0
        } else if width - span - left < room {
            left = width - span
        }
        return ComposerBulge(
            left  : left,
            right : left + span,
            height: size.height,
            round : ComposerBodyShape.cornerRadius
        )
    }

    /// The column between the swelling and `panel`: already tall, still close to the pointer.
    static func column(
        towards panel: ComposerBulge,
        at centre    : CGFloat
    ) -> ComposerBulge {
        ComposerBulge(
            left  : max(panel.left, centre - 90),
            right : min(panel.right, centre + 90),
            height: panel.height * 0.42,
            round : 34
        )
    }
}
#endif
