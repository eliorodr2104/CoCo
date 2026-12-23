#if os(macOS)
import SwiftUI

/// The light that runs once around a request as it comes in, to say that the agent stopped for an answer.
///
/// It is over in a moment and leaves nothing behind: the card that waits is flat, and costs nothing to keep.
struct RequestLight: View {

    let color: Color

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var turn = 0.0
    @State
    private var opacity = 1.0

    var body: some View {
        if !reducesMotion {
            CoCoRadii.shape(CoCoRadii.card)
                .strokeBorder(
                    AngularGradient(
                        stops : [
                            .init(color: color.opacity(0), location: 0.6),
                            .init(color: color, location: 0.97),
                            .init(color: color.opacity(0), location: 1),
                        ],
                        center: .center,
                        angle : .degrees(180 + turn)
                    ),
                    lineWidth: 1.25
                )
                .opacity(opacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.4)) { turn = 360 }
                    withAnimation(.easeOut(duration: 0.5).delay(1)) { opacity = 0 }
                }
        }
    }
}
#endif
