#if os(macOS)
import SwiftUI

/// The logo of a provider on a ground that tells how it stands: an empty place when it is not there, a warm one when it
/// waits for the person.
struct ProviderIconTile: View {

    static let side: CGFloat = 32

    let provider: ModelProvider
    /// Nil until it is known.
    let badge   : ProviderBadge?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let shape    = CoCoRadii.shape(CoCoRadii.control - 1)
        let isAbsent = badge?.isAbsent == true
        let isDimmed = isAbsent || badge == .disabled
        let warning  = badge?.needsAttention == true ? badge?.color : nil

        ProviderIcon(provider: provider, size: 18, showsBadge: false)
            .saturation(isDimmed ? 0 : 1)
            .opacity(isDimmed ? 0.55 : 1)
            .frame(width: Self.side, height: Self.side)
            .background((warning ?? .primary).opacity(isAbsent ? 0 : warning == nil ? SettingsInk.field : 0.14), in: shape)
            .overlay {
                shape.strokeBorder(
                    Color.primary.opacity(isAbsent ? 0.24 : SettingsInk.hairline),
                    style: StrokeStyle(lineWidth: 1, dash: isAbsent ? [3, 3] : [])
                )
            }
            .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: badge)
            .accessibilityHidden(true)
    }
}
#endif
