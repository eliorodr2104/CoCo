#if os(macOS)
import AppKit

/// Stands in a row for glyphs that are on their way to a quote's card, and lets them come and go softly.
final class QuoteGhostView: NSImageView {

    /// Every text the row has glyphs clear in, as it was.
    private var taken: [(storage: NSTextStorage, characters: NSRange, original: NSAttributedString)] = []

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func take(_ characters: NSRange, of storage: NSTextStorage) {
        taken.append((storage, characters, storage.attributedSubstring(from: characters)))
        storage.addAttributes([.foregroundColor: NSColor.clear, .underlineColor: NSColor.clear], range: characters)
    }

    func giveBack() {
        for (storage, characters, original) in taken where NSMaxRange(characters) <= storage.length {
            original.enumerateAttributes(in: NSRange(location: 0, length: original.length)) { attributes, range, _ in
                storage.setAttributes(
                    attributes,
                    range: NSRange(location: characters.location + range.location, length: range.length)
                )
            }
        }
        taken = []
    }

    func show(_ glyphs: CGImage, in area: CGRect) {
        frame        = area
        imageScaling = .scaleAxesIndependently
        image        = NSImage(cgImage: glyphs, size: area.size)
        setAccessibilityElement(false)
    }

    func fade(
        from start: CGFloat,
        to end    : CGFloat,
        duration  : TimeInterval
    ) async {
        alphaValue = start
        await NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            animator().alphaValue = end
        }
    }
}
#endif
