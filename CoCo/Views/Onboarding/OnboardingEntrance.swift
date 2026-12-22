#if os(macOS)
import SwiftUI

/// Brings one piece of a screen in after the box it belongs to has started to open: a short rise out
/// of a light blur, one piece after the other. It leaves at once, before the box closes on it.
struct OnboardingEntrance: ViewModifier {

    /// Place in the sequence. `nil` leaves the piece alone, for one whose container already enters.
    let order: Int?

    @Environment(\.onboardingEntersInParts)
    private var entersInParts

    @State
    private var hasEntered = false

    func body(content: Content) -> some View {
        let isVisible = hasEntered || !entersInParts || order == nil

        content
            .opacity(isVisible ? 1 : 0)
            .blur(radius: isVisible ? 0 : 4)
            .offset(y: isVisible ? 0 : 8)
            .onAppear {
                guard entersInParts, let order else {
                    hasEntered = true
                    return
                }
                withAnimation(.onboardingBox.delay(0.06 + Double(order) * 0.045)) {
                    hasEntered = true
                }
            }
            .transition(
                entersInParts
                    ? .asymmetric(
                        insertion: .identity,
                        removal  : .opacity.animation(.easeOut(duration: 0.08))
                    )
                    : .opacity
            )
    }
}

extension View {

    func onboardingEntrance(_ order: Int?) -> some View {
        modifier(OnboardingEntrance(order: order))
    }
}

extension Animation {

    /// The box that opens into the MCP form, and every later change of its size.
    static let onboardingBox = Animation.spring(response: 0.34, dampingFraction: 0.86)
}

extension EnvironmentValues {

    /// The screen opened out of a box of the previous one, so its pieces enter in sequence instead
    /// of the whole screen fading in. Always off with Reduce Motion.
    @Entry
    var onboardingEntersInParts = false
}
#endif
