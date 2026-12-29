import SwiftUI

/// One reflection crossing something as what it counts goes up: a chat's row when an answer arrives off screen, the
/// way back to the end when a message does. It is still before and after, and nothing is drawn.
struct ArrivalSheen: ViewModifier {

    private static let duration = 0.95

    /// Answers so far. Each one is a pass of light.
    let arrivals: Int
    var cornerRadius: CGFloat = CoCoRadii.control
    /// On the theme's accent, where only white shows.
    var isOnAccent  : Bool    = false

    @State
    private var isPassing = false

    @State
    private var progress: CGFloat = 0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @Environment(\.colorScheme)
    private var colorScheme

    func body(content: Content) -> some View {
        content
            .overlay {
                if isPassing {
                    band
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: arrivals) { before, now in
                if now > before { pass() }
            }
    }

    private var band: some View {
        // White would not show on a light sidebar: there the light takes the theme's accent.
        let isDark = colorScheme == .dark || isOnAccent
        let shape  = CoCoRadii.shape(cornerRadius)
        let light  = isDark ? AnyShapeStyle(.white) : AnyShapeStyle(.tint)

        return ZStack {
            Rectangle().fill(light).opacity(isDark ? 0.16 : 0.2)
            shape.strokeBorder(light).opacity(isDark ? 0.6 : 0.7)
        }
        .mask {
            GeometryReader { proxy in
                let width = proxy.size.width * 0.55
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black.opacity(0.25), location: 0.25),
                        .init(color: .black, location: 0.5),
                        .init(color: .black.opacity(0.25), location: 0.75),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint  : .trailing
                )
                .frame(width: width)
                // Leaning, as light across glass does.
                .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.4, d: 1, tx: 0.2 * proxy.size.height, ty: 0))
                .offset(x: -width + (proxy.size.width + width) * progress)
            }
        }
        .clipShape(shape)
    }

    private func pass() {
        guard !reducesMotion, !isPassing else { return }

        isPassing = true
        progress  = 0
        withAnimation(.easeInOut(duration: Self.duration), completionCriteria: .logicallyComplete) {
            progress = 1
        } completion: {
            isPassing = false
        }
    }
}
