#if os(macOS)
import SwiftUI

/// The chevron that leaves a screen, large enough to be found at a glance. It hangs in the margin,
/// left of the view it is laid over, so titles keep their edge.
struct OnboardingBackButton: View {

    let help  : String
    let action: () -> Void

    var body: some View {
        OnboardingIconButton(
            symbol    : "chevron.left",
            help      : help,
            size      : OnboardingLayout.chevronSize,
            symbolFont: .system(size: 18, weight: .semibold),
            action    : action
        )
        .offset(x: OnboardingLayout.chevronOffset)
    }
}
#endif
