#if os(macOS)
import SwiftUI

/// The quoted words as they stand at the top of a quote's card.
struct QuotePassageText: View {

    static let inset : CGFloat = 16
    /// From the bar beside the words to them.
    static let indent: CGFloat = 11

    let text  : String
    /// The lines of a file, and not words.
    var isCode = false

    var body: some View {
        Text(text)
            .font(.system(size: isCode ? 12 : 13, design: isCode ? .monospaced : .default))
            .foregroundStyle(Color(ComposerBox.quietLabel))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Self.inset + Self.indent)
            .padding(.trailing, Self.inset)
            .padding(.vertical, QuoteCardPlacement.headHeight)
    }

    /// Lines scrolled out go before they meet the card's edge or the note. At rest only the next line, if there
    /// is one, shows its top there.
    static var fade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: QuoteCardPlacement.headHeight)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: QuoteCardPlacement.headHeight)
        }
    }

    /// The words as a card `size` in size shows them before it is scrolled.
    static func picture(
        of text    : String,
        size       : CGSize,
        colorScheme: ColorScheme,
        scale      : CGFloat
    ) -> CGImage? {
        let renderer = ImageRenderer(
            content: QuotePassageText(text: text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipped()
                .mask(fade)
                .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = scale
        return renderer.cgImage
    }
}
#endif
