#if os(macOS)
import SwiftUI

/// Subtle bottom dock fade tinting behind the floating composer using the active theme ground.
struct ComposerDockFade: View {

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        LinearGradient(
            colors    : [
                Color(theme.groundColorName).opacity(0),
                Color(theme.groundColorName).opacity(0.38),
            ],
            startPoint: .top,
            endPoint  : .bottom
        )
        .allowsHitTesting(false)
    }
}
#endif
