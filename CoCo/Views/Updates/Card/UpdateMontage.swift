#if os(macOS)
import SwiftUI

/// `UpdateMontageView` in the theme's colours.
struct UpdateMontage: NSViewRepresentable {

    let phase: UpdateMontagePhase

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func makeNSView(context: Context) -> UpdateMontageView {
        UpdateMontageView()
    }

    func updateNSView(_ view: UpdateMontageView, context: Context) {
        let isDark = colorScheme == .dark
        let tint   = phase == .verifying ? UpdateInk.amber(in: colorScheme) : UpdateInk.accent(in: colorScheme, on: theme)
        view.show(
            phase,
            tint         : NSColor(tint),
            // The light on the line: white on a dark card, and no more than a brighter line on a light one.
            spark        : NSColor(tint.mix(with: .white, by: isDark ? 0.9 : 0.6)),
            reducesMotion: reducesMotion
        )
    }
}
#endif
