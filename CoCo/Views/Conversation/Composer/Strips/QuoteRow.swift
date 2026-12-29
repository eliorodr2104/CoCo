#if os(macOS)
import SwiftUI

/// One quote of the next message: a click on its words opens its card again.
struct QuoteRow: View {

    let quote    : MessageQuote
    let recipient: String
    /// Quotes made before this one, on the first row alone.
    let others   : Int
    let isOpen   : Bool
    /// Nothing on it yet.
    let isBlank  : Bool
    let onToggle : () -> Void
    let onEdit   : (CGRect) -> Void
    let onReveal : () -> Void
    let onRemove : () -> Void

    @State
    private var frame: CGRect = .zero

    private var edit: String {
        quote.note == nil ? "Add Note" : "Edit Note"
    }

    private var isComment: Bool { quote.anchor != nil }

    var body: some View {
        HStack(spacing: 10) {
            QuoteLabel(quote: quote, recipient: recipient, isBlank: isBlank)
                .stripAction(open, help: isComment ? "Edit this comment." : "\(edit) to this quote.")
                .accessibilityHint(edit)

            if others > 0 {
                ComposerTabMore(count: others, isOpen: isOpen, rows: "quotes", action: onToggle)
                    // Going, it is on the words that take its place.
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2)), removal: .identity))
            }

            ComposerTabCloseButton(title: isComment ? "Remove Comment" : "Remove Quote", help: isComment ? "Don’t say this." : "Don’t quote this.", action: onRemove)
                .opacity(isBlank ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: isBlank)
        }
        .modifier(ComposerTab())
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global).insetBy(dx: ComposerBodyShape.shoulderInset, dy: 0)
        } action: {
            frame = $0
        }
        .contextMenu {
            Group {
                Button(edit, systemImage: "pencil", action: open)
                Button(isComment ? "Show in File" : "Show Message", systemImage: isComment ? "doc.text.magnifyingglass" : "bubble.left", action: onReveal)
                Divider()
                Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
            }
            .menuIcons()
        }
    }

    private func open() {
        onEdit(frame)
    }
}
#endif
