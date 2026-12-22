#if os(macOS)
import SwiftUI

/// Neutral editor font picker that shows every family in its own typeface. A popover, because a
/// native menu draws its items in the system font.
struct OnboardingFontMenu: View {

    let families: [EditorFontFamily]
    @Binding
    var selection: EditorFontFamily

    @State
    private var isPresented = false

    @State
    private var hovered: EditorFontFamily?

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 6) {
                Text(selection.title)
                    .font(font(selection))
                    .lineLimit(1)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.secondary)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                Color.primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Editor font")
        .accessibilityValue(selection.title)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 2) {
                ForEach(families) { family in
                    row(family)
                }
            }
            .padding(6)
            .frame(width: 210)
        }
    }

    private func row(_ family: EditorFontFamily) -> some View {
        Button {
            selection   = family
            isPresented = false
        } label: {
            HStack(spacing: 8) {
                Text(family.title)
                    .font(font(family))
                    .lineLimit(1)

                Spacer(minLength: 8)

                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(family == selection ? 1 : 0)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                Color.primary.opacity(hovered == family ? 0.10 : 0),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hovered = hovering ? family : nil
        }
        .accessibilityLabel(family.title)
        .accessibilityAddTraits(family == selection ? .isSelected : [])
    }

    private func font(_ family: EditorFontFamily) -> Font {
        Font(family.nsFont(size: 13) as CTFont)
    }
}
#endif
