import SwiftUI

/// A line of light as long as what is left of something, over a dim track of what is gone. In dark appearances it gives
/// off light; in light ones it is ink with a faint shadow. It moves only when what it tells does.
struct NeonBar: View {

    static let height: CGFloat = 8

    /// How much of the text's colour the track is made of.
    static let track = 0.12
    /// How much of the bar's own colour, where all of it is gone.
    static let spentTrack = 0.24

    /// Of a corner in the middle of a line, where another part begins.
    private static let innerRadius: CGFloat = 1.5

    /// From 0 to 1.
    let fill : Double
    let color: Color
    /// Nothing is left, or nothing can be used: the track itself warns.
    var isSpent   = false
    /// Lines across the track, for what is not simply more or less.
    var isHatched = false
    /// The ends that are round. Another bar goes on after the others.
    var roundEnds = Edge.Set.horizontal
    /// Under the pointer, or chosen with the keyboard.
    var isLit     = false

    /// It fills up once, when it appears.
    @State
    private var isOn = false

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        let isDark = colorScheme == .dark

        GeometryReader { proxy in
            let width = Self.width(of: reducesMotion || isOn ? fill : 0, in: proxy.size)
            let track = Self.shape(height: proxy.size.height, roundEnds: roundEnds)

            ZStack(alignment: .leading) {
                track
                    .fill(isSpent ? color.opacity(Self.spentTrack) : .primary.opacity(Self.track))
                if isHatched {
                    NeonHatch()
                        .stroke(color.opacity(0.75), lineWidth: 1.25)
                        .clipShape(track)
                }
                if isSpent || isHatched {
                    track
                        .strokeBorder(color.opacity(0.7), lineWidth: 0.75)
                }
                // Sized, and not a shape that is drawn part of the way: animated, that one takes its gradient all along.
                Self.shape(height: proxy.size.height, roundEnds: width < proxy.size.width ? roundEnds.union(.trailing) : roundEnds)
                    .fill(LinearGradient(colors: Self.tube(of: color, in: colorScheme), startPoint: .top, endPoint: .bottom))
                    .shadow(color: color.opacity(isDark ? 0.55 : 0.3), radius: isDark ? (isLit ? 7 : 4.5) : 1.5, y: isDark ? 0 : 0.5)
                    .frame(width: width)
            }
        }
        .animation(reducesMotion ? nil : .smooth(duration: 0.55), value: isOn)
        .animation(reducesMotion ? nil : .smooth(duration: 0.55), value: fill)
        .onAppear { isOn = true }
        .accessibilityHidden(true)
    }

    /// Never narrower than half its height, unless there is nothing: a little that is left still shows.
    nonisolated static func width(
        of fill: Double,
        in size: CGSize
    ) -> CGFloat {
        guard fill > 0, size.width > 0 else { return 0 }
        return min(size.width, max(size.height / 2, size.width * min(fill, 1)))
    }

    /// Round where the bar ends, and nearly square where another part goes on.
    private static func shape(
        height   : CGFloat,
        roundEnds: Edge.Set
    ) -> UnevenRoundedRectangle {
        let round = height / 2
        let start = roundEnds.contains(.leading) ? round : min(round, innerRadius)
        let end   = roundEnds.contains(.trailing) ? round : min(round, innerRadius)
        return UnevenRoundedRectangle(
            topLeadingRadius    : start,
            bottomLeadingRadius : start,
            bottomTrailingRadius: end,
            topTrailingRadius   : end
        )
    }

    /// From its upper edge to its lower one: a bright core in a tube in the dark, and next to flat in the light, where
    /// a pale one would be lost on the ground.
    nonisolated static func tube(
        of color      : Color,
        in colorScheme: ColorScheme
    ) -> [Color] {
        colorScheme == .dark
            ? [color.mix(with: .white, by: 0.12), color.mix(with: .white, by: 0.42), color]
            : [color, color.mix(with: .black, by: 0.12)]
    }
}

#Preview("Neon bars · Dark") {
    VStack(spacing: 18) {
        NeonBar(fill: 0.72, color: .purple)
        NeonBar(fill: 0.16, color: .orange)
        NeonBar(fill: 0, color: .red, isSpent: true)
        NeonBar(fill: 0, color: .orange, isHatched: true)
    }
    .frame(width: 320, height: 90)
    .padding(24)
    .preferredColorScheme(.dark)
}
