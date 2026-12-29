#if os(macOS)
import SwiftUI

/// The dashboard's one colour. In dark appearances it is the theme's accent and gives off light; in
/// light ones it is that accent darkened into ink, with the faint shadow of something printed.
struct UsageInk: ViewModifier {

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.cocoTheme)
    private var theme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let ink    = Color(theme.accentColorName).mix(with: .black, by: isDark ? 0 : 0.22)

        content
            .foregroundStyle(ink)
            .shadow(color: isDark ? ink.opacity(0.55) : .black.opacity(0.14), radius: isDark ? 7 : 1.5, y: isDark ? 0 : 1)
    }
}

extension View {

    /// Draws a chart's marks in the dashboard's ink. The marks take it as `.foreground`.
    func usageInk() -> some View {
        modifier(UsageInk())
    }

    /// The small name over a block.
    func usageCaption() -> some View {
        font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
    }
}
#endif
