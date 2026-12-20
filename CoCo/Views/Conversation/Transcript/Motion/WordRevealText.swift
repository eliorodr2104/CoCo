#if os(macOS)
import AppKit
import SwiftUI

/// WordRevealText plays a text's words arriving (`WordReveal`) as the field under it lays it out, so each word lands
/// where the field draws it. Over an AppKit text field or text view (a SwiftUI `TextField` or `TextEditor`) it reads
/// the field's own layout (`Layout`): where its text starts, the width it wraps at and its padding, its font and
/// paragraph style, and the part it shows; a one-line field never wraps. Over anything else it lays out `text` in
/// `font`, wrapped to the view's width less `inset` on each side and starting `inset` from its top-left corner. Only
/// the words the field shows play, cut at the edge of the part it shows. It plays each time `token` changes, and
/// calls `completion` once the last word is in; a text of more than `WordReveal.wordLimit` words shows at once. It
/// plays at `pace`, a reply's unless the field asks for another.
///
/// It draws nothing at rest, takes no clicks and is hidden from VoiceOver: the field under it keeps the text, which
/// it hides only while the words arrive.
struct WordRevealText: NSViewRepresentable {

    let text      : String
    let font      : NSFont
    var color     : NSColor = .labelColor
    var inset     : CGSize = .zero
    var pace      = WordReveal.Pace.reply
    let token     : Int
    let completion: () -> Void

    func makeNSView(context: Context) -> Host { Host() }

    func updateNSView(
        _ host : Host,
        context: Context
    ) {
        guard host.played != token else { return }
        host.played  = token
        host.pending = Host.Play(
            text      : text,
            font      : font,
            color     : color,
            inset     : inset,
            pace      : pace,
            completion: completion
        )
        host.needsLayout = true
    }

    /// Host holds the reveal at its own size and plays once it is laid out, when the text's frames are known.
    final class Host: NSView {

        struct Play {
            let text      : String
            let font      : NSFont
            let color     : NSColor
            let inset     : CGSize
            let pace      : WordReveal.Pace
            let completion: () -> Void
        }

        var played : Int?
        var pending: Play?

        /// The frames of the words the last reveal played, in this view's coordinates.
        private(set) var words: [CGRect] = []

        /// Clips the reveal to the part of the field that shows text.
        private let clip = Clip()

        private var reveal = WordReveal()

        init() {
            super.init(frame: .zero)
            wantsLayer    = true
            clipsToBounds = true
            setAccessibilityElement(false)
            clip.wantsLayer = true
            clip.layer?.masksToBounds = true
            addSubview(clip)
            clip.addSubview(reveal)
        }

        required init?(coder: NSCoder) {
            nil
        }

        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            guard let play = pending, bounds.width > 0, bounds.height > 0 else { return }
            pending = nil
            let layout = Layout.reading(under: self) ?? Layout(
                inset: play.inset,
                in   : bounds.size
            )
            let visible = layout.visible.intersection(bounds)
            // A fresh reveal, so the words of a reveal still running go with it. It keeps this view's coordinates.
            reveal.removeFromSuperview()
            clip.frame = visible.isNull ? .zero : visible
            reveal     = WordReveal(frame: bounds.offsetBy(
                dx: -clip.frame.minX,
                dy: -clip.frame.minY
            ))
            clip.addSubview(reveal)
            let laid = Self.lay(
                play,
                layout : layout,
                visible: visible
            )
            words = laid.words
            guard laid.words.count <= WordReveal.wordLimit,
                  let picture = Self.picture(
                      laid,
                      size      : bounds.size,
                      scale     : window?.backingScaleFactor ?? 2,
                      appearance: effectiveAppearance
                  )
            else {
                // Out of this layout pass, so the view it ends is not changed inside it.
                Task { @MainActor in play.completion() }
                return
            }
            reveal.play(
                laid.words,
                in        : picture,
                pace      : play.pace,
                completion: play.completion
            )
        }

        /// Clip counts y down, as the host does, so the reveal inside it keeps the host's coordinates.
        private final class Clip: NSView {
            override var isFlipped: Bool { true }
        }

        /// Layout is how a field lays its text out, in the host's coordinates: where the text container starts, the
        /// width it wraps at (nil for one line that never wraps) and its line fragment padding, the text's attributes,
        /// and the part of the field that shows text.
        struct Layout {
            var origin    : CGPoint
            var width     : CGFloat?
            var padding   : CGFloat
            var attributes: [NSAttributedString.Key: Any]
            var visible   : CGRect

            /// The layout of a view that is no field: from `inset`, wrapped to `size` less `inset` on each side.
            init(
                inset  : CGSize,
                in size: CGSize
            ) {
                origin     = CGPoint(
                    x: inset.width,
                    y: inset.height
                )
                width      = max(1, size.width - 2 * inset.width)
                padding    = 0
                attributes = [:]
                visible    = CGRect(
                    origin: .zero,
                    size  : size
                )
            }

            init(
                origin    : CGPoint,
                width     : CGFloat?,
                padding   : CGFloat,
                attributes: [NSAttributedString.Key: Any],
                visible   : CGRect
            ) {
                self.origin     = origin
                self.width      = width
                self.padding    = padding
                self.attributes = attributes
                self.visible    = visible
            }

            /// The layout of the text field or text view under `host`, the one whose middle is inside it; nil when
            /// there is none.
            static func reading(under host: NSView) -> Layout? {
                guard let root = host.window?.contentView else { return nil }
                let area = host.convert(host.bounds, to: nil)
                var found: NSView?
                func search(_ view: NSView) {
                    guard found == nil, view !== host else { return }
                    if view is NSTextField || (view as? NSTextView)?.isFieldEditor == false {
                        // A text view taller than its box is placed by the scroll view that shows it.
                        let box   = (view as? NSTextView)?.enclosingScrollView ?? view
                        let frame = box.convert(box.bounds, to: nil)
                        if area.contains(CGPoint(
                            x: frame.midX,
                            y: frame.midY
                        )) {
                            found = view
                            return
                        }
                    }
                    view.subviews.forEach(search)
                }
                search(root)
                if let text = found as? NSTextView {
                    return reading(
                        text,
                        in   : host,
                        wraps: true
                    )
                }
                guard let field = found as? NSTextField else { return nil }
                // While the field is edited its field editor lays the text out.
                if let editor = field.currentEditor() as? NSTextView {
                    var layout = reading(
                        editor,
                        in   : host,
                        wraps: false
                    )
                    layout.visible = host.convert(
                        field.bounds,
                        from: field
                    )
                    return layout
                }
                // Not edited, the cell draws the text where the field editor would put it, a fragment's padding in.
                let title = field.cell?.titleRect(forBounds: field.bounds) ?? field.bounds
                return Layout(
                    origin    : host.convert(
                        title.origin,
                        from: field
                    ),
                    width     : nil,
                    padding   : fieldPadding,
                    attributes: field.font.map { [.font: $0] } ?? [:],
                    visible   : host.convert(
                        field.bounds,
                        from: field
                    )
                )
            }

            /// The line fragment padding of a field editor, which a text field's cell draws its text with.
            static let fieldPadding: CGFloat = 2

            private static func reading(
                _ text: NSTextView,
                in host: NSView,
                wraps  : Bool
            ) -> Layout {
                var attributes = text.typingAttributes
                if let font = text.font { attributes[.font] = font }
                if attributes[.paragraphStyle] == nil, let style = text.defaultParagraphStyle {
                    attributes[.paragraphStyle] = style
                }
                return Layout(
                    origin    : host.convert(
                        text.textContainerOrigin,
                        from: text
                    ),
                    width     : wraps ? text.textContainer?.size.width : nil,
                    padding   : text.textContainer?.lineFragmentPadding ?? 0,
                    attributes: attributes,
                    visible   : host.convert(
                        text.visibleRect,
                        from: text
                    )
                )
            }
        }

        /// The text laid out at `size`, and each word's frame in it, counting y down.
        private struct Laid {
            // A layout manager holds its storage weakly: without this the picture draws no glyph.
            let storage: NSTextStorage
            let manager: NSLayoutManager
            let origin : CGPoint
            let words  : [CGRect]
        }

        private static func lay(
            _ play : Play,
            layout : Layout,
            visible: CGRect
        ) -> Laid {
            var attributes = layout.attributes
            attributes[.font]            = attributes[.font] ?? play.font
            attributes[.foregroundColor] = play.color
            let storage   = NSTextStorage(
                string    : play.text,
                attributes: attributes
            )
            let manager   = NSLayoutManager()
            let container = NSTextContainer(size: CGSize(
                width : layout.width ?? .greatestFiniteMagnitude,
                height: .greatestFiniteMagnitude
            ))
            container.lineFragmentPadding = layout.padding
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            manager.ensureLayout(for: container)

            let origin = layout.origin
            var words: [CGRect] = []
            let string = play.text as NSString
            string.enumerateSubstrings(
                in     : NSRange(location: 0, length: string.length),
                options: [.byWords, .substringNotRequired]
            ) { _, range, _, _ in
                let glyphs = manager.glyphRange(
                    forCharacterRange   : range,
                    actualCharacterRange: nil
                )
                let rect = manager.boundingRect(
                    forGlyphRange: glyphs,
                    in           : container
                ).offsetBy(dx: origin.x, dy: origin.y)
                // Only the words the field shows: the rest stay where the field scrolls them.
                guard rect.intersects(visible) else { return }
                words.append(rect)
            }
            return Laid(
                storage: storage,
                manager: manager,
                origin : origin,
                words  : words
            )
        }

        /// The laid text drawn at `size` and `scale` in the colors of `appearance`, the picture the words are cut from.
        private static func picture(
            _ laid    : Laid,
            size      : CGSize,
            scale     : CGFloat,
            appearance: NSAppearance
        ) -> CGImage? {
            guard let context = CGContext(
                data            : nil,
                width           : Int((size.width * scale).rounded(.up)),
                height          : Int((size.height * scale).rounded(.up)),
                bitsPerComponent: 8,
                bytesPerRow     : 0,
                space           : CGColorSpaceCreateDeviceRGB(),
                bitmapInfo      : CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }

            // Drawn counting y down, as the picture's rows run.
            context.translateBy(
                x: 0,
                y: CGFloat(context.height)
            )
            context.scaleBy(
                x: scale,
                y: -scale
            )
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(
                cgContext: context,
                flipped  : true
            )
            appearance.performAsCurrentDrawingAppearance {
                guard let container = laid.manager.textContainers.first else { return }
                let glyphs = laid.manager.glyphRange(for: container)
                laid.manager.drawGlyphs(
                    forGlyphRange: glyphs,
                    at           : laid.origin
                )
            }
            NSGraphicsContext.restoreGraphicsState()
            return context.makeImage()
        }
    }
}
#endif
