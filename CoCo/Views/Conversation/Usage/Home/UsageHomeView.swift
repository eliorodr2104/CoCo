#if os(macOS)
import SwiftUI

/// The greeting and the usage history over the composer, drawn straight on the window's ground: light in dark
/// appearances, ink in light ones, one accent in both. What does not fit is left out whole, from the bottom up, so
/// it never scrolls.
struct UsageHomeView: View {

    let greeting: UsageGreeting
    let tally   : UsageTally
    /// `nil` while there is too little for the charts: the figures stand alone then.
    let digest  : UsageDigest?

    /// `nil` until the pane is measured.
    @State
    private var layout: UsageHomeLayout?

    @State
    private var hasEntered = false

    private var lowestRow: UsageHomeLayout.Row {
        guard let digest else { return .numbers }

        return digest.agents.isEmpty && digest.models.isEmpty ? .heatmap : .details
    }

    var body: some View {
        // Only this follows the size of the pane. The rows lie over it and hear of a size when it changes the layout.
        Color.clear
            .allowsHitTesting(false)
            .onGeometryChange(for: UsageHomeLayout.self) { [lowestRow] proxy in
                UsageHomeLayout(fitting: proxy.size, lowest: lowestRow)
            } action: { fitting in
                layout = fitting
            }
            .id(lowestRow)
            .overlay {
                if let layout {
                    rows(in: layout)
                        .modifier(UsagePaneCentering(height: layout.size.height))
                        .id(layout.isWide)
                        .transition(.opacity)
                        .onAppear { hasEntered = true }
                }
            }
            .animation(.easeOut(duration: 0.2), value: layout?.isWide)
    }

    private func rows(in layout: UsageHomeLayout) -> some View {
        // Every row is as wide as the layout, so that only the words and figures move when the charts go.
        let edge: HorizontalAlignment = layout.isTextOnly ? .center : .leading

        return ZStack(alignment: .top) {
            row(.greeting, in: layout) {
                heading(alignment: edge)
                    .frame(width: layout.size.width, alignment: Alignment(horizontal: edge, vertical: .top))
            }
            row(.numbers, in: layout) {
                UsageSummary(tally: tally, axis: .horizontal, alignment: edge)
                    .frame(width: layout.size.width, alignment: Alignment(horizontal: edge, vertical: .top))
            }
            if let digest {
                row(.heatmap, in: layout) {
                    HStack(alignment: .top, spacing: UsageHomeLayout.columnGap) {
                        UsageHeatmap(days: digest.days)
                        if layout.isWide {
                            UsageSummary(tally: tally, axis: .vertical)
                                .frame(width: UsageHomeLayout.sideWidth, alignment: .leading)
                        }
                    }
                    // The figures end where the heatmap does.
                    .fixedSize()
                }
                if lowestRow == .details {
                    row(.details, in: layout) { details(of: digest, in: layout) }
                }
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .top)
    }

    private func row(
        _ row: UsageHomeLayout.Row,
        in layout: UsageHomeLayout,
        @ViewBuilder content: () -> some View
    ) -> some View {
        content()
            .modifier(UsageEntrance(order: layout.order(of: row), hasEntered: hasEntered))
            .modifier(UsageRowPresence(isShown: layout.shows(row), top: layout.top(of: row)))
    }

    private func heading(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(greeting.title)
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.4)
                .accessibilityAddTraits(.isHeader)

            Text(greeting.detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    private func details(of digest: UsageDigest, in layout: UsageHomeLayout) -> some View {
        HStack(alignment: .top, spacing: UsageHomeLayout.columnGap) {
            if !digest.agents.isEmpty {
                UsageTrend(agents: digest.agents)
                    .frame(width: layout.isWide && digest.models.isEmpty ? layout.size.width : UsageHeatmap.width)
            }
            // In a narrow pane they show when there are no agents to compare.
            if !digest.models.isEmpty, layout.isWide || digest.agents.isEmpty {
                UsageModels(models: digest.models)
                    .frame(width: digest.agents.isEmpty ? layout.size.width : UsageHomeLayout.sideWidth)
            }
        }
    }
}
#endif
