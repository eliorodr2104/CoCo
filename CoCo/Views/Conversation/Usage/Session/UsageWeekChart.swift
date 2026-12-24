#if os(macOS)
import Charts
import SwiftUI

/// Turns a day over the last week.
struct UsageWeekChart: View {

    let week: UsageWeek

    var body: some View {
        let most = max(week.days.map(\.turns).max() ?? 1, 1)

        Chart(week.days) { day in
            // Every day has its place, one without turns too.
            BarMark(
                x       : .value("Day", day.date, unit: .day),
                y       : .value("Turns", most),
                width   : .fixed(16),
                stacking: .unstacked
            )
            .cornerRadius(4)
            .foregroundStyle(Color.primary.opacity(0.07))
            .accessibilityHidden(true)
            BarMark(
                x       : .value("Day", day.date, unit: .day),
                y       : .value("Turns", day.turns),
                width   : .fixed(16),
                stacking: .unstacked
            )
            .cornerRadius(4)
            .foregroundStyle(.foreground)
            .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide)))
            .accessibilityValue("\(day.turns) turns")
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                    .font(.system(size: 10))
                    // Not `.secondary`, which here is of the ink.
                    .foregroundStyle(Color.secondary)
            }
        }
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 68)
        .usageInk()
    }
}
#endif
