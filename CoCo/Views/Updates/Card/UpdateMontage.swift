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
        let accent = theme.prominent(in: colorScheme).fill
        view.show(
            phase,
            accent       : NSColor(accent),
            // The light on the line: white on a dark card, and deeper than the line on a light one.
            spark        : colorScheme == .dark ? .white : NSColor(accent.mix(with: .white, by: 0.55)),
            reducesMotion: reducesMotion
        )
    }
}
#endif
