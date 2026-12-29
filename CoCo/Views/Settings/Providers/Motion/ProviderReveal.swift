#if os(macOS)
import SwiftUI

/// Something that is only there at times: it opens and closes in place. What is under it moves with its edge, so
/// nothing is ever drawn over anything else, and it is gone from the pane once closed.
struct ProviderReveal<Content: View>: View {

    let isShown  : Bool
    /// Under a line like those between the rows of a card, which comes and goes with it.
    var isDivided = false

    @ViewBuilder
    let content: () -> Content

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isShown {
                VStack(alignment: .leading, spacing: 0) {
                    if isDivided {
                        Rectangle()
                            .fill(Color.primary.opacity(SettingsInk.hairline))
                            .frame(height: 1)
                            .padding(.leading, SettingsRowMetrics.inset)
                    }
                    content()
                }
                .transition(.providerSwap(reducesMotion: reducesMotion))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .clipped()
        // As one with the row it is under.
        .geometryGroup()
    }
}
#endif
