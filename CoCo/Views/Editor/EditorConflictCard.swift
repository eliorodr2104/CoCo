#if os(macOS)
import SwiftUI

/// What an agent has in the place of the lines above, which the person changed too, and the choice between the two.
///
/// It fills the room the text makes for it, from one side of the editor to the other.
struct EditorConflictCard: View {

    /// How many rows of what is in the file are shown.
    private static let rows = 10
    /// Around the code, which stands under the code it is to be compared with.
    private static let padding: CGFloat = 12

    let conflict: EditorConflict
    let language: EditorLanguage
    let style   : EditorStyle
    let width   : CGFloat
    /// Where the text begins beside it.
    let inset   : CGFloat
    let onChoose: (EditorConflict.Side) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    words
                    Spacer(minLength: 0)
                    buttons
                }
                VStack(alignment: .leading, spacing: 6) {
                    words
                    buttons
                }
            }
            if !conflict.external.isEmpty { code }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Self.padding)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Color(style.theme.surfaceColorName), in: CoCoRadii.shape(CoCoRadii.codeBox))
        .overlay { CoCoRadii.shape(CoCoRadii.codeBox).strokeBorder(.primary.opacity(0.08)) }
        .padding(.leading, inset - Self.padding)
        .padding(.trailing, 16)
        .padding(.top, 5)
        .padding(.bottom, 8)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .leading) {
            Color(style.theme.accentColorName)
                .frame(width: LineNumbers.barWidth)
                .padding(.leading, LineNumbers.barPlace)
        }
        // The line of the caret is as high as the room is.
        .background(Color(style.theme.groundColorName))
        .environment(\.colorScheme, style.appearance)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.words(for: conflict))
    }

    private var words: some View {
        HStack(spacing: 7) {
            if let provider = conflict.provider {
                ProviderIcon(provider: provider, size: 13)
                    .accessibilityHidden(true)
            }
            Text(Self.words(for: conflict))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(ComposerBox.quietLabel))
                .lineLimit(1)
        }
        .help("The file is saved once you choose")
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            Button(Self.acceptTitle(for: conflict.provider)) { onChoose(.external) }
                .help("Take what is in the file here. You can undo it.")
            Button("Keep Mine") { onChoose(.local) }
                .help("Keep what you wrote here, and save it")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .tint(.primary)
        .fixedSize()
    }

    private var code: some View {
        Text(CodeLanguageStyle.highlighted(Self.lines(of: conflict.external), language: language.tag, font: style.font))
            .font(Font(style.font as CTFont))
            .lineSpacing(style.typography.lineSpacing)
            .lineLimit(Self.rows)
            .help(conflict.external)
    }

    /// Without the break at the end, which would be a row of its own.
    private static func lines(of text: String) -> String {
        text.last?.isNewline == true ? String(text.dropLast()) : text
    }

    static func acceptTitle(for provider: ModelProvider?) -> String {
        provider == nil ? "Accept External" : "Accept Agent"
    }

    /// What happened to the lines above, in a few words.
    static func words(for conflict: EditorConflict) -> String {
        let who   = conflict.provider?.title ?? "Another app"
        let isOne = conflict.common.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count <= 2
        return switch (conflict.common.isEmpty, conflict.local.isEmpty, conflict.external.isEmpty) {
        case (true, _, _)    : "\(who) wrote something here too"
        case (_, true, _)    : "\(who) changed \(isOne ? "a line" : "lines") you deleted"
        case (_, _, true)    : "\(who) deleted \(isOne ? "this line" : "these lines")"
        case (_, false, false): "\(who) changed \(isOne ? "this line" : "these lines") too"
        }
    }
}
#endif
