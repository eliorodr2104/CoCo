#if os(macOS)
import AppKit

/// Paddings and columns of a tool line's card. The header, the steps and the state marks of both
/// share the same columns: the icon, the words, the time, the mark, the chevron.
nonisolated enum ToolCardMetrics {

    static let cornerRadius: CGFloat = CoCoRadii.codeBox
    static let padding     : CGFloat = 12

    static let icon   : CGFloat = 16
    static let iconGap: CGFloat = 8
    /// Where the words start.
    static let textInset = padding + icon + iconGap

    static let mark     : CGFloat = 12
    static let columnGap: CGFloat = 8
    static let timeWidth: CGFloat = 52
    /// What the words leave free after them.
    static let trailingInset = padding + 2 * mark + 2 * columnGap + timeWidth

    static let headerVertical: CGFloat = 9
    static let stepVertical  : CGFloat = 5
    /// Above the first step, the hairline included, and below the last one.
    static let stepsInset    : CGFloat = 6

    /// A step's box starts under its words, and its text keeps `boxPadding` inside it.
    static let boxMargin  = NSEdgeInsets(top: 2, left: textInset, bottom: 6, right: padding)
    static let boxPadding = CGSize(width: 10, height: 8)
    static let boxRadius  = CoCoRadii.mini

    /// The column of the chevron, and before it the one of the state marks, in a card that ends at `maxX`.
    static func chevron(in header: CGRect) -> CGRect {
        CGRect(x: header.maxX - padding - mark, y: header.midY - mark / 2, width: mark, height: mark)
    }

    static func stateMark(in line: CGRect) -> CGRect {
        chevron(in: line).offsetBy(dx: -mark - columnGap, dy: 0)
    }

    static func icon(in line: CGRect) -> CGRect {
        CGRect(x: line.minX + padding, y: line.midY - icon / 2, width: icon, height: icon)
    }

    static func box(in frame: CGRect) -> CGRect {
        CGRect(
            x     : frame.minX + boxMargin.left,
            y     : frame.minY + boxMargin.top,
            width : frame.width - boxMargin.left - boxMargin.right,
            height: frame.height - boxMargin.top - boxMargin.bottom
        )
    }
}
#endif
