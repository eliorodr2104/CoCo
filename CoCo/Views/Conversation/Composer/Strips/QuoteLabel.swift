#if os(macOS)
import AppKit
import SwiftUI

/// Whose words a quote is, the start of them and of what the person says about them, on one line. A comment has its file
/// and the lines there in place of the first two. The line is a single piece: when it changes it does so from its start
/// to its end, whatever is long or short in it.
struct QuoteLabel: View {

    private static let textFont     : NSFont = .systemFont(ofSize: 12.5)
    private static let morphDuration: CFTimeInterval = 0.44

    let quote    : MessageQuote
    let recipient: String
    /// Without its words, which come in when this changes.
    let isBlank  : Bool

    private var head: (name: String, rest: String) {
        guard let anchor = quote.anchor else { return (quote.isFromPerson ? "You" : recipient, quote.excerpt) }

        return (anchor.name, anchor.span + (anchor.isOutdated ? ", outdated" : ""))
    }

    private var runs: [MetalBlurTextRun] {
        guard !isBlank else { return [] }

        var runs = [
            MetalBlurTextRun(text: head.name, font: .systemFont(ofSize: 12, weight: .medium), color: .primary),
            MetalBlurTextRun(text: head.rest, font: Self.textFont, color: Color(ComposerBox.quietLabel), gap: 7),
        ]
        if let note = quote.note?.firstWrittenLine {
            runs += [
                MetalBlurTextRun(text: "|", font: Self.textFont, color: .primary.opacity(0.25), gap: 7),
                MetalBlurTextRun(text: note, font: Self.textFont, color: .primary, gap: 7),
            ]
        }
        return runs
    }

    var body: some View {
        HStack(spacing: 7) {
            icon
                .frame(width: 14)
                .opacity(isBlank ? 0 : 1)
                .animation(.easeOut(duration: 0.14), value: isBlank)

            MetalBlurText(
                runs,
                duration  : Self.morphDuration,
                fillsWidth: true
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ((quote.anchor.map { ["Comment on \($0.name)", $0.words] } ?? [head.name, head.rest]) + [quote.note].compactMap(\.self))
                .joined(separator: ", ")
        )
    }

    @ViewBuilder
    private var icon: some View {
        if let anchor = quote.anchor, let icon = FileExtensionIcon.image(forExtension: anchor.fileExtension, pointSize: 12) {
            Image(nsImage: icon)
        } else {
            Image(systemName: "quote.opening")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(ComposerBox.quietLabel))
        }
    }
}
#endif
