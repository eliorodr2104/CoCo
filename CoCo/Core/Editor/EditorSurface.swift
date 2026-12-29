import Foundation

/// What shows a document, and the way to its text that keeps the undo, the caret and what is in sight right.
///
/// The document knows nothing else of it, nor what it is made of.
@MainActor
protocol EditorSurface: AnyObject {

    /// The characters that are selected, or where the caret is.
    var selection: NSRange { get }

    /// Whether an input method is in the middle of a word. It knows the word by its place, so nothing is to be edited then.
    var isComposing: Bool { get }

    /// Which line a character is in, counted from 0. Nil when that is not known at once.
    func line(at offset: Int) -> Int?

    /// Makes the edits as one step that can be undone. They come in order, none over another.
    func apply(_ edits: [TextEdit])

    /// Comments, duplicates or moves the lines at the carets, while the text has the keyboard and can be written.
    func perform(_ action: ShortcutAction)

    /// Puts the caret on a line, counted from 1 as links do, and brings it into sight.
    func reveal(line: Int, column: Int?)

    /// Selects some characters and brings them into sight.
    func select(_ range: NSRange)

    /// Marks places in the text, and the one of them the person is at.
    func mark(_ places: [NSRange], current: NSRange?)

    /// Shows what the document has to say between its lines: what there is to choose, to take back, or was said of them.
    func showCards()

    /// Brings the lines with some characters into sight, with what stands under them.
    func show(_ range: NSRange)

    /// Whether what is typed goes to the text.
    var hasKeyboard: Bool { get }

    /// Has it as soon as the text is on screen.
    func takeKeyboard()
}
