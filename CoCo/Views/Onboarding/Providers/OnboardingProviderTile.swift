#if os(macOS)
import SwiftUI

/// A provider on the welcome stage: the tile, its state and its name, which is always visible
/// because some providers share a logo. The focused tile stands physically above the others: raised,
/// slightly larger, with a shadow under it. With Reduce Motion it is only lit and shaded.
struct OnboardingProviderTile: View {

    static let focusScale: CGFloat = 1.04

    let provider : ModelProvider
    let state    : OnboardingTileState
    let isFocused: Bool
    let side     : CGFloat
    let iconSide : CGFloat
    let labelSize: CGFloat
    let namespace: Namespace.ID
    /// Called while the pointer moves over the tile, not only when it enters.
    let onHover  : () -> Void
    let action   : () -> Void

    /// How far the focused tile rises.
    private var lift: CGFloat { (side * 0.05).rounded() }

    /// Real sizes rather than a scale effect, which would grow the glass and leave what is on it.
    private var scale: CGFloat { isFocused && !reducesMotion ? Self.focusScale : 1 }

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                OnboardingTileSurface(
                    provider     : provider,
                    state        : state,
                    side         : side * scale,
                    iconSide     : iconSide * scale,
                    isLifted     : isFocused,
                    isInteractive: true,
                    namespace    : namespace
                )
                .frame(width: side, height: side)
                .offset(y: isFocused && !reducesMotion ? -lift : 0)

                Text(provider.title)
                    .font(.system(size: labelSize, weight: isFocused ? .semibold : .medium))
                    .foregroundStyle(isFocused ? Color.primary : Color.secondary)
                    .fixedSize()
                    // The name may be wider than its tile; the row is spaced by tiles alone.
                    .frame(width: side, height: labelSize + 3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(
            reducesMotion ? .linear(duration: 0.12) : .spring(response: 0.3, dampingFraction: 0.75),
            value: isFocused
        )
        .onContinuousHover { phase in
            if case .active = phase {
                onHover()
            }
        }
        .accessibilityLabel("\(provider.title), \(state.title)")
        .accessibilityAddTraits(isFocused ? .isSelected : [])
    }
}
#endif
