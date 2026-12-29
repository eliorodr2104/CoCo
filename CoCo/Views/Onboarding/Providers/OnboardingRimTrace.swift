#if os(macOS)
import SwiftUI

/// Point of light traveling along a tile's border while its provider is being verified.
struct OnboardingRimTrace: View {

    let cornerRadius: CGFloat

    @State
    private var turns = 0.0

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Color.primary, lineWidth: 2)
            .mask {
                if reducesMotion {
                    Color.black.opacity(0.6)
                } else {
                    AngularGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .clear, location: 0.62),
                            .init(color: .black, location: 0.97),
                            .init(color: .clear, location: 1),
                        ],
                        center: .center
                    )
                    // Covers the corners at every angle.
                    .scaleEffect(1.6)
                    .rotationEffect(.degrees(360 * turns))
                }
            }
            .onAppear {
                guard !reducesMotion else { return }
                withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) {
                    turns = 1
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
#endif
