#if os(macOS)
import AppKit
import CodeEditTextView

/// What is drawn where a space or a tab is, for whoever wants to see them.
final class EditorInvisibles: InvisibleCharactersDelegate {

    private static let tab: UInt16 = 0x09

    var font  = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    var color = NSColor.tertiaryLabelColor

    /// The space that does not break a line, too.
    let triggerCharacters: Set<UInt16> = [tab, 0x20, 0xA0]

    /// They are kept by their font and color.
    func invisibleStyleShouldClearCache() -> Bool { false }

    func invisibleStyle(for character: UInt16, at range: NSRange, lineRange: NSRange) -> InvisibleCharacterStyle? {
        .replace(replacementCharacter: character == Self.tab ? "→" : "·", color: color, font: font)
    }
}
#endif
