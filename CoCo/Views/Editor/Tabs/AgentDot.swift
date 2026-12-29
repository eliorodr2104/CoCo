#if os(macOS)
import SwiftUI

/// Says that somebody else is at a file, beside its name: a dot in the light that is around what they wrote there. It goes
/// out with that.
struct AgentDot: View {

    static let size: CGFloat = 7

    let light: HunkGlow.Light?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ZStack {
            if let light {
                Circle()
                    .fill(
                        LinearGradient(
                            colors    : EditorThemeMapper.light(of: light.provider, for: theme, appearance: colorScheme).map { Color($0) },
                            startPoint: .topLeading,
                            endPoint  : .bottomTrailing
                        )
                    )
                    .opacity(light.isFading ? 0 : 1)
                    .animation(reducesMotion ? nil : .easeInOut(duration: HunkGlow.fade / .seconds(1)), value: light.isFading)
                    .transition(.opacity)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: light != nil)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The same for who can not see it.
    static func words(for light: HunkGlow.Light?) -> String? {
        light.map { "\($0.provider?.title ?? "Another app") is editing it" }
    }
}
#endif
