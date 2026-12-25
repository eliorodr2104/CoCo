#if os(macOS)
import SwiftUI

/// The frames of a second before and now, against the 120 the display has, as bars of light. The lit band is where the
/// app is when nothing records it. The figures are README's.
struct FrameRateChart: View {

    private struct Gain: Identifiable {
        let title : String
        let before: Int
        let now   : Int
        var id: String { title }
    }

    private static let rates = [
        Gain(title: "Open a 1,500-line diff", before: 76, now: 99),
        Gain(title: "Scroll it", before: 50, now: 102),
        Gain(title: "Open Details", before: 54, now: 97),
    ]
    private static let pauses = [
        Gain(title: "Typing stall", before: 54, now: 12),
        Gain(title: "Welcome pause", before: 325, now: 130),
    ]
    private static let unrecorded = 110...119
    private static let limit      = 120
    private static let rowHeight : CGFloat = 50
    private static let plotHeight = CGFloat(rates.count) * rowHeight + 6
    /// Room for half of the axis' last number.
    private static let width      = HighlightPreview.size.width - 12

    /// The bars start out as long as they were, and grow to what they are.
    @State
    private var isNow = false

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    private var accent: Color {
        UpdateInk.accent(in: colorScheme, on: theme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            legend
                .frame(width: Self.width)
                .padding(.bottom, 8)

            ZStack(alignment: .topLeading) {
                grid
                band
                VStack(spacing: 0) {
                    ForEach(Self.rates) { bars($0) }
                }
            }
            .frame(width: Self.width, height: Self.plotHeight, alignment: .topLeading)

            axis
            pauses
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onAppear {
            withAnimation(reducesMotion ? nil : .spring(duration: 0.9, bounce: 0.1).delay(0.2)) { isNow = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Frames per second, before and now")
        .accessibilityValue(
            Self.rates.map { "\($0.title): \($0.before) to \($0.now)" }.joined(separator: ", ")
                + ". 110 to 119 when nothing records the screen. "
                + Self.pauses.map { "\($0.title): \($0.before) to \($0.now) milliseconds" }.joined(separator: ", ")
        )
    }

    private func x(_ rate: Int) -> CGFloat {
        CGFloat(rate) / CGFloat(Self.limit) * Self.width
    }

    // MARK: Around the bars

    private var legend: some View {
        HStack(spacing: 14) {
            key("Before") { Capsule().fill(Color.primary.opacity(0.42)).frame(width: 14, height: 4) }
            key("Now") { Capsule().fill(accent).frame(width: 14, height: 8) }
            Spacer(minLength: 8)
            key("110–119, not recording") { Rectangle().fill(accent.opacity(0.35)).frame(width: 10, height: 10) }
        }
    }

    private func key(_ title: String, @ViewBuilder _ mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.quiet)
        }
    }

    private var grid: some View {
        ForEach([0, 30, 60, 90, Self.limit], id: \.self) { rate in
            Rectangle()
                .fill(Color.primary.opacity(rate == 0 ? 0.28 : 0.1))
                .frame(width: 1, height: Self.plotHeight)
                .offset(x: x(rate) - 0.5)
        }
    }

    private var band: some View {
        let start = x(Self.unrecorded.lowerBound), end = x(Self.unrecorded.upperBound)

        return Rectangle()
            .fill(LinearGradient(colors: [accent.opacity(0.34), accent.opacity(0.14)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) { accent.frame(height: 2) }
            .frame(width: end - start, height: Self.plotHeight)
            .offset(x: start)
    }

    private var axis: some View {
        ZStack(alignment: .topLeading) {
            ForEach([0, 30, 60, 90, Self.limit], id: \.self) { rate in
                Text(rate == Self.limit ? "120 Hz" : "\(rate)")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize()
                    .frame(width: 0, alignment: rate == 0 ? .leading : rate == Self.limit ? .trailing : .center)
                    .offset(x: x(rate) + (rate == Self.limit ? 12 : 0))
            }
        }
        .frame(width: Self.width, height: 14, alignment: .topLeading)
        .padding(.top, 5)
    }

    // MARK: Bars

    private func bars(_ gain: Gain) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(gain.title)
                    .font(.system(size: 12.5, weight: .medium))
                change(gain, unit: "fps")
            }
            .padding(.horizontal, 4)
            // The grid stops for the words.
            .background(Color(theme.surfaceColorName))
            .padding(.leading, 4)
            .frame(height: 20)

            neon(width: x(isNow ? gain.now : gain.before))
                .frame(height: 10)
                .padding(.top, 2)
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .fill(Color.primary.opacity(0.42))
                .frame(width: x(gain.before), height: 4)
                .padding(.top, 4)
        }
        .frame(width: Self.width, height: Self.rowHeight, alignment: .topLeading)
    }

    /// Wide and faint around the bar in place of a blur, and a bright line inside it.
    private func neon(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            ForEach([(18, 0.10), (14, 0.18)], id: \.0) { height, strength in
                UnevenRoundedRectangle(bottomTrailingRadius: height / 2, topTrailingRadius: height / 2)
                    .fill(accent.opacity(strength))
                    .frame(width: width + (height - 10) / 2, height: height)
            }
            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                .fill(LinearGradient(colors: [accent.opacity(0.75), accent], startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: 10)
            Capsule()
                .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                .frame(width: max(width - 6, 0), height: 2)
        }
    }

    private var pauses: some View {
        HStack(spacing: 24) {
            ForEach(Self.pauses) { gain in
                HStack(spacing: 6) {
                    Text(gain.title)
                        .font(.system(size: 12.5, weight: .medium))
                    change(gain, unit: "ms")
                }
            }
        }
    }

    private func change(_ gain: Gain, unit: String) -> some View {
        HStack(spacing: 4) {
            Text("\(gain.before) →")
                .foregroundStyle(SettingsInk.quiet)
            Text("\(gain.now) \(unit)")
                .fontWeight(.semibold)
        }
        .font(.system(size: 12.5).monospacedDigit())
    }
}
#endif
