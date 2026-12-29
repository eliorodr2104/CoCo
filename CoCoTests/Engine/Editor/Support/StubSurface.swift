import AppKit
@testable import CoCo

/// Shows nothing, and keeps what it was asked for.
@MainActor
final class StubSurface: EditorSurface {

    private let storage: NSTextStorage

    private(set) var applied : [[TextEdit]] = []
    private(set) var revealed: [Int] = []
    private(set) var marked  : [NSRange] = []
    private(set) var current : NSRange?
    private(set) var shown   : NSRange?
    /// How often it was told that there are others.
    private(set) var cardsShown = 0

    var selection   = NSRange(location: 0, length: 0)
    var hasKeyboard = false
    var isComposing = false

    init(_ storage: NSTextStorage) {
        self.storage = storage
    }

    func line(at offset: Int) -> Int? { nil }

    func apply(_ edits: [TextEdit]) {
        applied.append(edits)
        for edit in edits.reversed() { storage.replaceCharacters(in: edit.range, with: edit.text) }
    }

    func perform(_ action: ShortcutAction) {}

    func reveal(line: Int, column: Int?) { revealed.append(line) }

    func select(_ range: NSRange) { selection = range }

    func mark(_ places: [NSRange], current: NSRange?) { (marked, self.current) = (places, current) }

    func showCards() { cardsShown += 1 }

    func show(_ range: NSRange) { shown = range }

    func takeKeyboard() { hasKeyboard = true }
}
