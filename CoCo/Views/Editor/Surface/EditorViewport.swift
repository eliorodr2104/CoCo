#if os(macOS)
import AppKit
import CodeEditTextView

/// Tells the layout of the text how much there is of it from side to side.
///
/// CodeEditTextView 0.12 forgets its widest line as soon as it has found it. Where lines are not broken the text was never
/// wider than the window then, and the end of a long line out of reach. `CodeEditorSurface` has the room for that line
/// among the text's insets instead, which are not to be taken from what a selection can cover: that is seen to here. All
/// else the text view answers itself.
final class EditorViewport: TextLayoutManagerDelegate {

    private weak var textView: CodeTextView?

    init(_ textView: CodeTextView) {
        self.textView = textView
    }

    func textViewportSize() -> CGSize {
        guard let textView else { return .zero }

        let size = textView.textViewportSize()
        return textView.wrapLines ? size : CGSize(width: max(size.width, textView.frame.width) + textView.textInsets.right, height: size.height)
    }

    var visibleRect: NSRect { textView?.visibleRect ?? .zero }

    func layoutManagerHeightDidUpdate(newHeight: CGFloat) { textView?.layoutManagerHeightDidUpdate(newHeight: newHeight) }

    func layoutManagerMaxWidthDidChange(newWidth: CGFloat) { textView?.layoutManagerMaxWidthDidChange(newWidth: newWidth) }

    func layoutManagerTypingAttributes() -> [NSAttributedString.Key: Any] { textView?.layoutManagerTypingAttributes() ?? [:] }

    func layoutManagerYAdjustment(_ yAdjustment: CGFloat) { textView?.layoutManagerYAdjustment(yAdjustment) }
}
#endif
