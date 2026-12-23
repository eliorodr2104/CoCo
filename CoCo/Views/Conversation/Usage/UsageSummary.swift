#if os(macOS)
import SwiftUI

/// The three figures of the period, turns first.
struct UsageSummary: View {

    let digest: UsageDigest
    let axis  : Axis

    var body: some View {
        let layout = axis == .vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 28))

        layout {
            figure(digest.turns.formatted(), digest.turns == 1 ? "turn" : "turns", size: axis == .vertical ? 34 : 26)
            figure(digest.activeDays.formatted(), "active days", size: axis == .vertical ? 19 : 26)
            if let tokens = digest.tokens {
                figure(
                    tokens.formatted(.number.notation(.compactName).precision(.significantDigits(1...3))),
                    "tokens",
                    size: axis == .vertical ? 19 : 26
                )
                .help("Read and written in CoCo, cached ones aside, as reported by the agents.")
            }
        }
        .fixedSize()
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
