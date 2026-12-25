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
            neighbour    : NSColor(UpdateInk.neighbour(of: tint, in: colorScheme)),
            // Near white it would be a stripe on the line, and on a light ground any paler is hard to see.
            spark        : NSColor(isDark ? tint.mix(with: .white, by: 0.2) : tint),
            reducesMotion: reducesMotion
        )
    }
}
#endif
