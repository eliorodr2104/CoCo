#if os(macOS)
import AppKit

/// Paddings and columns of a tool line. The line and its steps share them: the icon, on the edge of the text
/// above and below, the words with the chevron right after them, and the time at the column's end.
nonisolated enum ToolLineMetrics {

    static let icon   : CGFloat = 16
    static let iconGap: CGFloat = 8
    /// Where the words start.
    static let textInset = icon + iconGap

    static let mark     : CGFloat = 12
    static let columnGap: CGFloat = 6
    static let timeWidth: CGFloat = 52
    /// What the words leave free after them.
    static let trailingInset = 2 * columnGap + mark + timeWidth

    /// What the words of a plan's step leave free after them, for its chevron.
    static let planTrailing: CGFloat = 2 * columnGap + mark

    static let headerVertical: CGFloat = 6
    static let stepVertical  : CGFloat = 6
    /// Between the line and its first step, and below the last one.
    static let stepsInset    : CGFloat = 5
    /// Between a step's words and its boxes, between the two, and from there to the next step.
    static let boxGap        : CGFloat = 5
    static let boxesGap      : CGFloat = 8
    static let stepGap       : CGFloat = 12

    /// The boxes under a step's words, beside the thread.
    static let boxPadding: CGFloat = 13
    static let boxRadius = CoCoRadii.control
    /// The Copy button at a box's end, and the room words leave it.
    static let copySide    : CGFloat = 22
    static let controlsRoom: CGFloat = copySide + 10
    /// How far around the words the hover and the focus reach.
    static let outset: CGFloat = 8
    /// The bar beside a line that failed.
    static let failureBar: CGFloat = 2.5
    /// The band of a failure's box with what can be done about it.
    static let actionsHeight: CGFloat = 38

    static func icon(in line: CGRect) -> CGRect {
        CGRect(x: line.minX, y: line.midY - icon / 2, width: icon, height: icon)
    }

    static func chevron(in header: CGRect) -> CGRect {
        CGRect(x: header.maxX - trailingInset + columnGap, y: header.midY - mark / 2, width: mark, height: mark)
    }

    /// The box in a block's frame, which has the room beside the thread too.
    static func box(in frame: CGRect) -> CGRect {
        CGRect(x: frame.minX + textInset, y: frame.minY, width: frame.width - textInset, height: frame.height)
    }
}
#endif
