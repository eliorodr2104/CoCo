#if os(macOS)
import SwiftUI

/// Borderless macOS HIG-aligned icon button with no resting circular background.
/// Shows a subtle rounded hover tint, a generous hit target, tooltip, and accessibility label.
/// A new `symbol` morphs out of the old one.
struct OnboardingIconButton: View {

    let symbol    : String
    let help      : String
    var isDisabled: Bool = false
    var size      : CGFloat = 24
    var symbolFont: Font = .system(size: 12.5, weight: .medium)
    let action    : () -> Void

    @State
    private var isHovered = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// Named colors, not hierarchical styles: those would follow the window's accent tint.
    private var symbolColor: Color {
        if isDisabled { return Color.secondary.opacity(0.5) }
        return isHovered ? .primary : .secondary
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(symbolFont)
                .contentTransition(reducesMotion ? .opacity : .symbolEffect(.replace))
                .foregroundStyle(symbolColor)
                .frame(width: size, height: size)
                .background(
                    Color.primary.opacity(isHovered && !isDisabled ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(help)
        .accessibilityLabel(help)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}
#endif
