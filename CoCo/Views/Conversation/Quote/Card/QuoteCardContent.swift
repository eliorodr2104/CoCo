#if os(macOS)
import SwiftUI

/// What is on a quote's card: the passage, only to read, as the top of the card, and under it what the person
/// says about it.
struct QuoteCardContent: View {

    static let radius: CGFloat = 20
    /// The second ground of a card, for what is not the answer to it. A comment on code has its own words on it.
    static let secondGround = Color.primary.opacity(0.08)

    private static let passageLines: Int = 4
    private static let noteLines   : Int = 5
    private static let reach       : CGFloat = 400
    /// Under a button that is not the main one: over the card's glass the system may draw none of its own.
    private static let pill = Color.primary.opacity(0.1)
    /// Far more than anyone scrolls through here, and little enough to lay out at once.
    private static let shownLength : Int = 6_000

    let quote       : MessageQuote
    let isNew       : Bool
    /// Not while its words are on their way.
    let showsPassage: Bool

    /// What the words' places follow from.
    private struct Placement: Equatable {

        let layouts: Text.LayoutKey.Value
        let band   : CGSize
    }

    @Binding
    var note: String

    /// Where the passage's words are, or nil while they are scrolled.
    let onLayout: (QuotePassageLayout?) -> Void
    let onRemove: () -> Void
    let onCancel: () -> Void
    let onSave  : () -> Void

    @State
    private var focusRequest = 0

    @State
    private var isScrolled = false

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            passage

            ComposerField(
                text        : $note,
                placeholder : "Add a note about this…",
                onSubmit    : onSave,
                returnSends : true,
                focusRequest: focusRequest,
                maximumLines: Self.noteLines
            )
            .padding(.top, 12)
            .padding(.horizontal, QuotePassageText.inset)

            buttons
                .padding(.top, 10)
                .padding(.horizontal, QuotePassageText.inset)
                .padding(.bottom, 12)
        }
        .onAppear {
            focusRequest += 1
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isNew ? "New quote" : "Quote")
    }

    private var shownText: String {
        Self.shownText(of: quote)
    }

    static func shownText(of quote: MessageQuote) -> String {
        let shown = quote.text.prefix(shownLength)
        return shown.endIndex == quote.text.endIndex ? quote.text : shown + "…"
    }

    /// The top of the card itself, from edge to edge: the card's own outline rounds its corners.
    private var passage: some View {
        // The first lines give the height, and the rest scrolls inside it.
        QuotePassageText(text: shownText, isCode: quote.anchor != nil)
            .lineLimit(Self.passageLines)
            .hidden()
            .overlay {
                GeometryReader { band in
                    ScrollView {
                        QuotePassageText(text: shownText, isCode: quote.anchor != nil)
                            .textSelection(.enabled)
                            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                                reader(of: layouts, in: band.size)
                            }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .contentMargins(.vertical, QuoteCardPlacement.headHeight, for: .scrollIndicators)
                    .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.minY > 0.5 } action: { _, isScrolled in
                        self.isScrolled = isScrolled
                    }
                }
                .mask(QuotePassageText.fade)
                .opacity(showsPassage ? 1 : 0)
            }
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(quote.isFromPerson ? Color(theme.accentColorName) : Color(ComposerBox.quietLabel).opacity(0.7))
                    .frame(width: 2)
                    .padding(.leading, QuotePassageText.inset)
                    .padding(.vertical, QuoteCardPlacement.headHeight)
            }
            .background(alignment: .bottom) {
                // Past the card's edges, as the glass is wider than the card while it moves.
                Self.secondGround
                    .overlay(alignment: .bottom) {
                        Color.primary.opacity(0.1)
                            .frame(height: 1)
                    }
                    .padding([.top, .horizontal], -Self.reach)
                    .allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                quote.anchor.map { "\($0.name), \($0.words)" } ?? (quote.isFromPerson ? "Quoted from your message" : "Quoted from a reply")
            )
    }

    /// Tells where the words came to stand, which only the text itself knows.
    private func reader(
        of layouts: Text.LayoutKey.Value,
        in band   : CGSize
    ) -> some View {
        GeometryReader { proxy in
            Color.clear
                .onChange(of: Placement(layouts: isScrolled ? [] : layouts, band: band), initial: true) { _, new in
                    onLayout(new.layouts.first.map {
                        QuotePassageLayout(of: shownText, in: $0.layout, at: proxy[$0.origin], size: band)
                    })
                }
        }
        .allowsHitTesting(false)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if !isNew {
                Button("Remove", role: .destructive, action: onRemove)
                    .background(Self.pill, in: .capsule)
                    .help("Don’t quote this.")
            }
            Spacer(minLength: 0)
            Button("Cancel", action: onCancel)
                .background(Self.pill, in: .capsule)
                .help("Close without saving the note (Esc).")
            Button("Save", action: onSave)
                .buttonStyle(.borderedProminent)
                .tint(Color(theme.accentColorName))
                .help("Quote this in your next message (↩). Use ⇧↩ for a new line.")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.regular)
        .tint(.primary)
    }
}
#endif
