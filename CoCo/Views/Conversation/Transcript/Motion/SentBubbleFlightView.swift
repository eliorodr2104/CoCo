#if os(macOS)
import SwiftUI

/// SentBubbleFlightView draws a `SentBubbleFlight`: a person's bubble on Liquid Glass at the
/// flight's frame, carrying the draft's text and turning into the bubble the transcript draws.
///
/// It overlays the composer inside the composer's `ComposerGlassContainer`, so the bubble's glass
/// blends with the composer's as it leaves it. It takes no clicks.
struct SentBubbleFlightView: View {

    let flight: SentBubbleFlight

    /// This view's origin in global space, which the flight's frames are in.
    @State
    private var origin: CGPoint = .zero

    @Environment(\.accessibilityReduceTransparency)
    private var reducesTransparency

    private var shape: RoundedRectangle {
        RoundedRectangle(
            cornerRadius: BubblePath.cornerRadius,
            style       : .continuous
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear

            if let launch = flight.launch {
                bubble(launch)
                    .id(launch.id)
            }
        }
        .onGeometryChange(for: CGPoint.self) { proxy in
            proxy.frame(in: .global).origin
        } action: { point in
            origin = point
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func bubble(_ launch: SentBubbleFlight.Launch) -> some View {
        let frame = flight.frame

        return onGlass(
            ZStack(alignment: .topLeading) {
                Image(nsImage: launch.text)
                    .offset(
                        x: SentBubbleFlight.padding.width,
                        y: SentBubbleFlight.padding.height
                    )
                    .opacity(flight.showsBubble ? 0 : 1)

                if let drawn = flight.bubble {
                    Image(nsImage: drawn)
                        .opacity(flight.showsBubble ? 1 : 0)
                }
            }
            .frame(
                width    : frame.width,
                height   : frame.height,
                alignment: .topLeading
            )
            .clipShape(shape)
        )
        // Appearing in place, not grown out of the composer's glass beside it.
        .glassEffectTransition(.identity)
        .offset(
            x: frame.minX - origin.x,
            y: frame.minY - origin.y
        )
        .transition(.opacity)
        .onAppear {
            flight.rise()
        }
    }

    /// `view` on glass while the flight shows it. The glass turns to identity glass rather than going
    /// away: removed glass would dissolve where it was dropped instead of travelling with the bubble.
    @ViewBuilder
    private func onGlass(_ view: some View) -> some View {
        if #available(macOS 26, *), !reducesTransparency {
            view.glassEffect(
                flight.showsGlass ? .regular : .identity,
                in: shape
            )
        } else {
            view.background {
                Color.clear
                    .liquidGlassSurface(in: shape)
                    .opacity(flight.showsGlass ? 1 : 0)
            }
        }
    }
}
#endif
