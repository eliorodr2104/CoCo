#if os(macOS)
import SwiftUI

/// The three figures of the period, turns first: in a line, or in a column with the turns at its top and the others
/// at its foot.
struct UsageSummary: View {

    let digest: UsageDigest
    let axis  : Axis

    var body: some View {
        switch axis {
            case .horizontal:
                HStack(alignment: .firstTextBaseline, spacing: 28) {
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
        figure(digest.turns.formatted(), digest.turns == 1 ? "turn" : "turns", size: size)
    }

    @ViewBuilder
    private func others(size: CGFloat) -> some View {
        figure(digest.activeDays.formatted(), "active days", size: size)
        if let tokens = digest.tokens {
            figure(
                tokens.formatted(.number.notation(.compactName).precision(.significantDigits(1...3))),
                "tokens",
                size: size
            )
            .help("Read and written in CoCo, cached ones aside, as reported by the agents.")
        }
    }

    private func figure(_ value: String, _ unit: String, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: size, weight: .semibold))
                .tracking(size > 30 ? -0.8 : -0.2)
            Text(unit)
                .usageCaption()
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
