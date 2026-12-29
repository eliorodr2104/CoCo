#if os(macOS)
import AppKit

/// Where one of a message's quotes stands in its row: a band across the top of the message's own surface,
/// with the start of the quoted words and what the person says about them.
nonisolated struct RowQuote: Sendable, Hashable {

    /// What the parts of a quote measure.
    struct Size: Sendable, Hashable {

        let text : CGSize
        /// The width text was measured in.
        let width: CGFloat
        let note : CGSize?

        var height: CGFloat {
            2 * RowQuote.padding + text.height + (note.map { RowQuote.noteGap + $0.height } ?? 0)
        }
    }

    static let padding: CGFloat = 10
    static let noteGap: CGFloat = 3
    /// More of that under some code: what is said of it stands clear of it.
    static let codeGap: CGFloat = 3
    static let bar    : CGFloat = 2
    /// From the bar's leading edge, which is where the message's text starts, to the quote's.
    static let indent : CGFloat = 10

    /// All of the quote, from edge to edge of the surface.
    let band: CGRect
    let bar : CGRect
    let text: CGRect
    let note: CGRect?

    /// The bands one under the other from the top of `surface`, their bars `inset` into it.
    static func placed(
        _ sizes: [Size],
        in surface: CGRect,
        inset     : CGFloat
    ) -> [RowQuote] {
        var y = surface.minY
        return sizes.map { size in
            let band = CGRect(x: surface.minX, y: y, width: surface.width, height: size.height)
            y = band.maxY

            let text = CGRect(
                x     : band.minX + inset + indent,
                y     : band.minY + padding,
                width : size.width,
                height: size.text.height
            )
            return RowQuote(
                band: band,
                bar : CGRect(
                    x     : band.minX + inset,
                    y     : text.minY,
                    width : bar,
                    height: band.height - 2 * padding
                ),
                text: text,
                note: size.note.map {
                    CGRect(x: text.minX, y: text.maxY + noteGap, width: size.width, height: $0.height)
                }
            )
        }
    }
}
#endif
