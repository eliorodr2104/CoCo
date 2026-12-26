#if os(macOS)
import SwiftUI

/// The usage history over the composer, drawn straight on the window's ground: light in dark
/// appearances, ink in light ones, one accent in both. What does not fit is left out whole, so it never
/// scrolls.
struct UsageHomeView: View {

    /// With the heatmap and the gap, as wide as the composer under it.
    private static let sideWidth: CGFloat = 184
    private static let columnGap: CGFloat = 40
    private static let rowGap   : CGFloat = 32
    private static let width    : CGFloat = UsageHeatmap.width + columnGap + sideWidth

    let digest     : UsageDigest
    let projectName: String?

    @State
    private var hasEntered = false

    private var hasDetails: Bool {
        !digest.agents.isEmpty || !digest.models.isEmpty
    }

    var body: some View {
        ViewThatFits {
            wide(heading: true, details: hasDetails)
            wide(heading: false, details: hasDetails)
            wide(heading: true, details: false)
            wide(heading: false, details: false)
            narrow(details: !digest.agents.isEmpty)
            narrow(details: false)
            row(0) { UsageSummary(digest: digest, axis: .horizontal) }
            Color.clear
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { hasEntered = true }
    }

    private func wide(heading: Bool, details: Bool) -> some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            if heading {
                row(0) { title }
            }
            row(1) {
                HStack(alignment: .top, spacing: Self.columnGap) {
                    UsageHeatmap(days: digest.days)
                    UsageSummary(digest: digest, axis: .vertical)
                        .frame(width: Self.sideWidth, alignment: .leading)
                }
                // The figures end where the heatmap does.
                .fixedSize()
            }
            if details {
                row(2) {
                    HStack(alignment: .top, spacing: Self.columnGap) {
                        if !digest.agents.isEmpty {
                            UsageTrend(agents: digest.agents)
                                .frame(width: digest.models.isEmpty ? Self.width : UsageHeatmap.width)
                        }
                        if !digest.models.isEmpty {
                            UsageModels(models: digest.models)
                                .frame(width: digest.agents.isEmpty ? Self.width : Self.sideWidth)
                        }
                    }
                }
            }
        }
        .fixedSize()
        .padding(.vertical, 12)
    }

    private func narrow(details: Bool) -> some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            row(0) { UsageSummary(digest: digest, axis: .horizontal) }
            row(1) { UsageHeatmap(days: digest.days) }
            if details {
                row(2) {
                    UsageTrend(agents: digest.agents)
                        .frame(width: UsageHeatmap.width)
                }
            }
        }
        .fixedSize()
        .padding(.vertical, 12)
    }

    private func row(
        _ order: Int,
        @ViewBuilder content: () -> some View
    ) -> some View {
        content().modifier(UsageEntrance(order: order, hasEntered: hasEntered))
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("What should we build?")
                .font(.system(size: 26, weight: .bold))
                .tracking(-0.4)
                .accessibilityAddTraits(.isHeader)

            if projectName == nil {
                Text("Choose a project folder below to start.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
#endif
