#if os(macOS)
import SwiftUI

/// One light for each agent that is connected, with a glow that goes from one to the next.
struct ProviderLights: NSViewRepresentable {

    let count: Int

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func makeNSView(context: Context) -> ProviderLightsView {
        ProviderLightsView()
    }

    func updateNSView(
        _ view : ProviderLightsView,
        context: Context
    ) {
        view.show(count, color: NSColor(Color.green.legible(in: colorScheme, on: theme)).cgColor)
        view.updateFlow(reducesMotion: reducesMotion)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : ProviderLightsView,
        context   : Context
    ) -> CGSize? {
        ProviderLightsView.size(of: count)
    }
}
#endif
