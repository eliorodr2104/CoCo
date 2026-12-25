#if os(macOS)
import AppKit
import SwiftUI

/// The frames of a second before and now, as thin tubes of light, against what the two kinds of display can show: the
/// limit of the one this window is on is lit. The band is where the app is on the faster one when nothing records it, as
/// something did for the bars. The figures are README's.
struct FrameRateChart: View {

    private struct Gain: Identifiable {
        let title : String
        let before: Int
        let now   : Int
        var id: String { title }
    }

    private static let rates = [
        Gain(title: "Open a big diff", before: 76, now: 99),
        Gain(title: "Scroll it", before: 50, now: 102),
        Gain(title: "Open Details", before: 54, now: 97),
    ]
    private static let pauses = [
        Gain(title: "Typing stall", before: 54, now: 12),
        Gain(title: "Welcome pause", before: 325, now: 130),
    ]
    private static let unrecorded = 110...119
    private static let limit      = DisplayRate.Tier.proMotion.rawValue
    private static let rowHeight : CGFloat = 50
    private static let barHeight : CGFloat = 5
    private static let plotHeight = CGFloat(rates.count) * rowHeight + 6
    /// Room for the light of the last limit.
    private static let width      = HighlightPreview.size.width - 12

    /// The bars start out as long as they were, and grow to what they are.
    @State
    private var isNow = false

    @State
    private var display: DisplayRate?

    @State
    private var anchor = NSView()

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
                limits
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
        .background { WindowAnchor(view: anchor) }
        .onAppear {
            // Not in its window yet.
            Task { findDisplay() }
            withAnimation(reducesMotion ? nil : .spring(duration: 0.9, bounce: 0.1).delay(0.2)) { isNow = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { _ in findDisplay() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Frames per second, before and now")
        .accessibilityValue(
            Self.rates.map { "\($0.title): \($0.before) to \($0.now)" }.joined(separator: ", ")
                + ". 110 to 119 when nothing records the screen. "
                + (display.map { "Your display: \($0.rate) hertz. " } ?? "")
                + Self.pauses.map { "\($0.title): \($0.before) to \($0.now) milliseconds" }.joined(separator: ", ")
        )
    }

    private func findDisplay() {
        display = (anchor.window?.screen).map { DisplayRate(rate: $0.maximumFramesPerSecond) }
    }

    private func x(_ rate: Int) -> CGFloat {
        CGFloat(rate) / CGFloat(Self.limit) * Self.width
    }

    // MARK: Around the bars

    private var legend: some View {
        HStack(spacing: 14) {
            words("While recording")
            key("Before") { Capsule().fill(Color.primary.opacity(0.48)).frame(width: 14, height: 2) }
            key("Now") { Capsule().fill(accent).frame(width: 14, height: Self.barHeight) }
            Spacer(minLength: 8)
            key("110–119, not recording") { zone.frame(width: 9, height: 11) }
        }
    }

    private func key(_ title: String, @ViewBuilder _ mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            words(title)
        }
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(SettingsInk.quiet)
    }

    /// Where the bars start, and as far as each kind of display can show them.
    private var limits: some View {
        ZStack(alignment: .topLeading) {
            line(at: 0)
            ForEach(DisplayRate.Tier.allCases, id: \.self) { tier in
                line(at: tier.rawValue)
                if display?.tier == tier {
                    ForEach(UpdateInk.glow, id: \.spread) { spread, strength in
                        accent.opacity(strength)
                            .frame(width: 2 + 2 * spread, height: Self.plotHeight)
                            .offset(x: x(tier.rawValue) - 1 - spread)
                    }
                    accent
                        .frame(width: 2, height: Self.plotHeight)
                        .offset(x: x(tier.rawValue) - 1)
                }
            }
        }
    }

    private func line(at rate: Int) -> some View {
        Color.primary.opacity(0.28)
            .frame(width: 1, height: Self.plotHeight)
            .offset(x: x(rate) - 0.5)
    }

    private var band: some View {
        let start = x(Self.unrecorded.lowerBound), end = x(Self.unrecorded.upperBound)

        return zone
            .frame(width: end - start, height: Self.plotHeight)
            .offset(x: start)
    }

    /// Lit on a display that can show it. The limit is the other end of it.
    private var zone: some View {
        let color = display?.tier == .proMotion ? accent : Color.primary.opacity(0.48)

        return color.opacity(0.18)
            .overlay(alignment: .leading) { color.frame(width: 1) }
    }

    private var axis: some View {
        ZStack(alignment: .topLeading) {
            ForEach(DisplayRate.Tier.allCases, id: \.self) { tier in
                let isYours = display?.tier == tier
                let isLast  = tier.rawValue == Self.limit
                Text(tier.title)
                    .font(.system(size: 11, weight: isYours ? .semibold : .regular))
                    .foregroundStyle(isYours ? accent : SettingsInk.quiet)
                    .fixedSize()
                    .frame(width: 0, alignment: isLast ? .trailing : .center)
                    .offset(x: x(tier.rawValue) + (isLast ? 12 : 0))
            }
        }
        .frame(width: Self.width, height: 14, alignment: .topLeading)
        .padding(.top, 6)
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
                .frame(height: Self.barHeight)
                .padding(.top, 5)
            UnevenRoundedRectangle(bottomTrailingRadius: 1, topTrailingRadius: 1)
                .fill(Color.primary.opacity(0.48))
                .frame(width: x(gain.before), height: 2)
                .padding(.top, 6)
        }
        .frame(width: Self.width, height: Self.rowHeight, alignment: .topLeading)
    }

    /// The line of `UpdateMontageView`, straight: from one hue to its neighbour, and faint around it in place of a blur.
    private func neon(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            ForEach(UpdateInk.glow, id: \.spread) { spread, strength in
                let height = Self.barHeight + 2 * spread
                UnevenRoundedRectangle(bottomTrailingRadius: height / 2, topTrailingRadius: height / 2)
                    .fill(accent.opacity(strength))
                    .frame(width: width + spread, height: height)
            }
            UnevenRoundedRectangle(bottomTrailingRadius: Self.barHeight / 2, topTrailingRadius: Self.barHeight / 2)
                .fill(LinearGradient(colors: [UpdateInk.neighbour(of: accent, in: colorScheme), accent], startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: Self.barHeight)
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
