#if os(macOS)
import SwiftUI

/// The three figures of the period, turns first: in a line, or in a column with the turns at its top and the others
/// at its foot.
struct UsageSummary: View {

    /// Of a centred figure: as wide as most get, so that they are evenly apart and the middle one is in the middle.
    private static let columnWidth: CGFloat = 90

    private let tally    : UsageTally
    private let axis     : Axis
    /// Of each number and its unit.
    private let alignment: HorizontalAlignment

    init(tally: UsageTally, axis: Axis, alignment: HorizontalAlignment = .leading) {
        self.tally     = tally
        self.axis      = axis
        self.alignment = alignment
    }

    init(digest: UsageDigest, axis: Axis) {
        self.init(tally: UsageTally(digest), axis: axis)
    }

    var body: some View {
        switch axis {
            case .horizontal:
                HStack(alignment: .firstTextBaseline, spacing: alignment == .center ? 10 : 28) {
                    turns(size: 26)
                    others(size: 26)
                }
                .fixedSize()
            case .vertical:
                VStack(alignment: .leading, spacing: 0) {
                    turns(size: 40)
                    Spacer(minLength: 14)
                    HStack(alignment: .firstTextBaseline, spacing: 24) {
                        others(size: 19)
                    }
                }
        }
    }

    private func turns(size: CGFloat) -> some View {
        figure(tally.turns.formatted(), tally.turns == 1 ? "turn" : "turns", size: size)
    }

    @ViewBuilder
    private func others(size: CGFloat) -> some View {
        figure(tally.activeDays.formatted(), tally.activeDays == 1 ? "active day" : "active days", size: size)
        if let tokens = tally.tokens {
            figure(
                tokens.formatted(.number.notation(.compactName).precision(.significantDigits(1...3))),
                "tokens",
                size: size
            )
            .help("Read and written in CoCo, cached ones aside, as reported by the agents.")
        }
    }

    private func figure(_ value: String, _ unit: String, size: CGFloat) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(value)
                .font(.system(size: size, weight: .semibold))
                .tracking(size > 30 ? -0.8 : -0.2)
            Text(unit)
                .usageCaption()
        }
        .frame(minWidth: alignment == .center ? Self.columnWidth : nil)
        .accessibilityElement(children: .combine)
    }
}
#endif
