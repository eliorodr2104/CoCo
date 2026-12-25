#if os(macOS)
import SwiftUI

/// One command of the menu. What marks the chosen one lies under all of them, so a row is not laid out again when the
/// highlight goes by: only its accessibility trait changes.
struct ComposerCommandRow: View {

    static let height: CGFloat = 42

    let command: AgentCommand
    let index  : Int
    let menu   : ComposerCommandMenu
    let choose : (AgentCommand) -> Void

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        Button {
            choose(command)
        } label: {
            HStack(spacing: 10) {
                badge
                words
            }
            .padding(.leading, 9)
            // Room for the highlight's key, kept in every row so that no text moves when it comes.
            .padding(.trailing, ComposerCommandHighlight.keyWidth + 16)
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("/\(command.name), \(command.kind.title)")
        .accessibilityValue([command.hint, command.detail].compactMap(\.self).joined(separator: ", "))
        .modifier(Chosen(menu: menu, index: index))
    }

    /// Apart from the row, which the highlight then does not make again as it goes by.
    private struct Chosen: ViewModifier {

        let menu : ComposerCommandMenu
        let index: Int

        func body(content: Content) -> some View {
            content.accessibilityAddTraits(index == menu.highlighted ? [.isButton, .isSelected] : .isButton)
        }
    }

    private var badge: some View {
        let color = command.kind.color(in: colorScheme)
        return Image(systemName: command.kind.symbolName)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 24, height: 24)
            .background(color.opacity(0.13), in: CoCoRadii.shape(CoCoRadii.mini))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: "/\(command.name)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .layoutPriority(1)
                if let hint = command.hint {
                    Text(verbatim: hint)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(ComposerBox.quietLabel))
                }
            }
            if let detail = command.detail {
                Text(verbatim: detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color(ComposerBox.quietLabel))
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }
}
#endif
