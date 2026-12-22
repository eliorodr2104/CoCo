#if os(macOS)
import SwiftUI

/// Where a view is on the onboarding's screen, with the size that screen had, so whoever uses it can
/// tell a view that moved from a window that was resized.
nonisolated struct OnboardingPlacement: Equatable, Sendable {

    /// Named by `OnboardingView`, around all of its stages. The window's own coordinates would not do:
    /// while it is resized they are off for a moment by the height it has just gained or lost.
    static let space = NamedCoordinateSpace.named("onboarding")

    let frame     : CGRect
    let windowSize: CGSize

    init(_ proxy: GeometryProxy) {
        frame      = proxy.frame(in: Self.space)
        windowSize = proxy.bounds(of: Self.space)?.size ?? .zero
    }
}
#endif
