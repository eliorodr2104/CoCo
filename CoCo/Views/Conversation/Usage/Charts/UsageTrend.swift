#if os(macOS)
import Charts
import SwiftUI

/// Turns per day of each agent over the last 30 days: one small chart apiece on a shared scale, so
/// they compare by height and need no colours to tell them apart.
struct UsageTrend: View {

    let agents: [UsageDigest.Agent]

    var body: some View {
        let most = max(agents.flatMap(\.days).map(\.turns).max() ?? 1, 1)

        VStack(alignment: .leading, spacing: 10) {
            Text("Agents, last \(UsageDigest.trendDays) days")
                .usageCaption()

            HStack(alignment: .top, spacing: 22) {
                ForEach(agents) { agent in
                    VStack(alignment: .leading, spacing: 8) {
                        Chart(agent.days) { day in
                            AreaMark(
                                x: .value("Day", day.date),
                                y: .value("Turns", day.turns)
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(
                                .linearGradient(
                                    stops: [
                                        .init(color: .primary.opacity(0.10), location: 0),
                                        .init(color: .primary.opacity(0), location: 1),
                                    ],
                                    startPoint: .top,
                                    endPoint  : .bottom
                                )
                            )
                            LineMark(
                                x: .value("Day", day.date),
                                y: .value("Turns", day.turns)
                            )
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .foregroundStyle(.foreground)
                        }
                        .chartYScale(domain: 0 ... most)
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartLegend(.hidden)
                        // As tall as makes the block end with the models beside it.
                        .frame(height: 68)
                        .usageInk()

                        HStack(spacing: 5) {
                            ProviderIcon(provider: agent.provider, size: 12, showsBadge: false)
                            Text(agent.provider.title)
                                .font(.system(size: 12, weight: .medium))
                            Text(agent.turns.formatted())
                                .usageCaption()
                        }
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help("\(agent.provider.title): \(agent.turns) turns in \(UsageDigest.trendDays) days")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(agent.provider.title)
                    .accessibilityValue("\(agent.turns) turns in \(UsageDigest.trendDays) days")
                }
            }
        }
    }
}
#endif
