#if os(macOS)
import SwiftUI

/// Stands where a value will be, as large as it will be.
struct ProviderShimmer: NSViewRepresentable {

    let width : CGFloat
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    func makeNSView(context: Context) -> ProviderShimmerView {
        ProviderShimmerView()
    }

    func updateNSView(
        _ view : ProviderShimmerView,
        context: Context
    ) {
        view.cornerRadius = min(height / 2, CoCoRadii.mini)
        view.updateSweep(reducesMotion: reducesMotion)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView    : ProviderShimmerView,
        context   : Context
    ) -> CGSize? {
        // It gives way before what is beside it does.
        CGSize(width: min(width, proposal.width ?? width), height: height)
    }
}
#endif
