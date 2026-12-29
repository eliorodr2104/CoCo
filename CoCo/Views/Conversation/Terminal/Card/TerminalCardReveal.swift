#if os(macOS)
import SwiftUI

/// The glass of the terminal's card, which comes and goes with it. Under Reduce Motion it only fades.
struct TerminalCardReveal: Transition {

    static let opening = Animation.spring(response: 0.34, dampingFraction: 0.86)
    static let reduced = Animation.easeOut(duration: 0.11)

    let reducesMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let shape = TerminalCardShape(progress: phase.isIdentity || reducesMotion ? 1 : 0)

        content
            .clipShape(shape)
            .contentShape(shape)
            .modifier(QuoteCardGlass(shape: shape, hasEdge: true, isVisible: phase.isIdentity))
            .allowsHitTesting(phase.isIdentity)
    }
}
#endif
