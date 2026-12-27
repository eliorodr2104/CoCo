#if os(macOS)
import SwiftUI

extension AnyTransition {

    private static let leaving  = 0.12
    private static let arriving = 0.2

    /// For one thing in the place of another: the earlier one is gone before the next begins to show.
    static func providerSwap(reducesMotion: Bool) -> AnyTransition {
        guard !reducesMotion else { return .identity }

        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: arriving).delay(leaving)),
            removal  : .opacity.animation(.easeOut(duration: leaving))
        )
    }
}
#endif
