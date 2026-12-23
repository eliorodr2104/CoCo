#if os(macOS)
import AppKit

/// Paddings and columns of a tool line. The line and its steps share them: the icon, on the edge of the text
/// above and below, the words, and right after the words the chevron, the mark and the time.
nonisolated enum ToolLineMetrics {

    static let icon   : CGFloat = 16
    static let iconGap: CGFloat = 8
    /// Where the words start.
    static let textInset = icon + iconGap

    static let mark     : CGFloat = 12
    static let columnGap: CGFloat = 6
    static let timeWidth: CGFloat = 52
    /// What the words leave free after them.
    static let trailingInset = 3 * columnGap + 2 * mark + timeWidth

    static let headerVertical: CGFloat = 5
    static let stepVertical  : CGFloat = 5
    /// Between the line and its first step, and below the last one.
    static let stepsInset    : CGFloat = 2

    /// What a step printed hangs under its words, beside the thread, with no box around it.
    static let outputMargin = NSEdgeInsets(top: 2, left: textInset, bottom: 8, right: 0)
    /// The Copy button at its end.
    static let copySide: CGFloat = 22
    /// How far around the words the hover and the focus reach.
    static let outset: CGFloat = 6

    static func icon(in line: CGRect) -> CGRect {
        CGRect(x: line.minX, y: line.midY - icon / 2, width: icon, height: icon)
    }

    static func chevron(in header: CGRect) -> CGRect {
        CGRect(x: header.maxX - trailingInset + columnGap, y: header.midY - mark / 2, width: mark, height: mark)
    }

    /// The mark comes after the chevron, or in its place in a line that does not open.
    static func stateMark(
        in line: CGRect,
        opens  : Bool
    ) -> CGRect {
        chevron(in: line).offsetBy(dx: opens ? mark + columnGap : 0, dy: 0)
    }

    static func output(in frame: CGRect) -> CGRect {
        CGRect(
            x     : frame.minX + outputMargin.left,
            y     : frame.minY + outputMargin.top,
            width : frame.width - outputMargin.left - outputMargin.right,
            height: frame.height - outputMargin.top - outputMargin.bottom
        )
    }
}
#endif
