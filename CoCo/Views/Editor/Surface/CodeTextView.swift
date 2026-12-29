#if os(macOS)
import AppKit
import CodeEditTextView

/// The text of the editor, with what CodeEditTextView leaves to be said from within.
final class CodeTextView: TextView, NSMenuItemValidation {

    /// Adds to the menu of a right click, which has Cut, Copy and Paste by then. The click tells where it was.
    var onMenu: ((NSMenu, NSEvent) -> Void)?

    var pasteboard = NSPasteboard.general

    /// How much is to be added to where it scrolls to by itself, once.
    var takeGrowth: () -> CGFloat = { 0 }

    /// Those that have their rows: the lines in sight, and some around them.
    var madeLines: TextLayoutManager.YPositionIterator {
        let sight = visibleRect.insetBy(dx: 0, dy: -layoutManager.verticalLayoutPadding)
        return layoutManager.linesStartingAt(max(sight.minY, 0), until: sight.maxY)
    }

    /// Where the rows of a line end, without the room that is kept under them. One without any characters has no such room.
    static func end(of line: TextLineStorage<TextLine>.TextLinePosition) -> CGFloat {
        let rows = height(of: line.data)
        return line.yPos + (line.range.isEmpty || rows == 0 ? line.height : rows)
    }

    /// How high the rows of a line are, without what is under them.
    static func height(of line: TextLine) -> CGFloat {
        line.lineFragments.reduce(0) { $0 + $1.data.scaledHeight }
    }

    /// Every row that is laid out is added again, at the bottom. One that is there already would be drawn again for it.
    override func addSubview(
        _ view             : NSView,
        positioned place   : NSWindow.OrderingMode,
        relativeTo neighbor: NSView?
    ) {
        guard !(view is LineFragmentView) || view.superview !== self else { return }

        super.addSubview(view, positioned: place, relativeTo: neighbor)
    }

    override func scroll(_ point: NSPoint) {
        super.scroll(NSPoint(x: point.x, y: point.y + takeGrowth()))
    }

    /// `menu(for:)`, which makes the menu, can only be overridden where it is written. AppKit asks this right after it.
    override func willOpenMenu(
        _ menu    : NSMenu,
        with event: NSEvent
    ) {
        super.willOpenMenu(menu, with: event)
        onMenu?(menu, event)
    }

    /// The words alone, and only where some are selected: otherwise what was copied before would be gone for nothing.
    override func copy(_ sender: AnyObject) {
        let words = selected.map(textStorage.mutableString.substring(with:))
        guard !words.isEmpty else { return }

        pasteboard.clearContents()
        pasteboard.setString(words.joined(separator: layoutManager.detectedLineEnding.rawValue), forType: .string)
    }

    /// Without this it would take away the character before the caret.
    override func cut(_ sender: AnyObject) {
        guard isEditable, !selected.isEmpty else { return }

        // One step to undo, in however many places.
        _undoManager?.beginUndoGrouping()
        super.cut(sender)
        _undoManager?.endUndoGrouping()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action.map(NSStringFromSelector) {
        case "copy:" : !selected.isEmpty
        case "cut:"  : isEditable && !selected.isEmpty
        case "paste:": isEditable
        case "undo:" : undoManager?.canUndo == true
        case "redo:" : undoManager?.canRedo == true
        default      : true
        }
    }

    private var selected: [NSRange] {
        selectionManager.textSelections.map(\.range).filter { $0.length > 0 }
    }
}
#endif
