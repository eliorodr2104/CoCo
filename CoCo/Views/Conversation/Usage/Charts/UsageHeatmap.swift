#if os(macOS)
import Charts
import SwiftUI

/// Turns per day over 26 weeks: a column per week, a row per weekday. The day under the pointer is
/// told in the caption, so nothing covers the chart.
struct UsageHeatmap: View {

    private static let cell   : CGFloat = 13
    private nonisolated static let pitch: CGFloat = 16
    nonisolated static let width: CGFloat = CGFloat(UsageDigest.weeks) * pitch
    private static let height : CGFloat = 7 * pitch

    let days: [UsageDigest.Day]

    @State
    private var pointed: UsageDigest.Day?

    var body: some View {
        // Four steps are as many as the eye tells apart in one hue; the busiest day sets the top one.
        let most = max(days.map(\.turns).max() ?? 1, 1)

        VStack(alignment: .leading, spacing: 10) {
            Text(caption)
                .usageCaption()

            Chart(Array(days.enumerated()), id: \.element.id) { index, day in
                RectangleMark(
                    x     : .value("Week", index / 7),
                    y     : .value("Weekday", 6 - index % 7),
                    width : .fixed(Self.cell),
                    height: .fixed(Self.cell)
                )
                .cornerRadius(3)
                .foregroundStyle(
                    day.turns == 0
                        ? AnyShapeStyle(Color.primary.opacity(pointed == day ? 0.2 : 0.07))
                        : AnyShapeStyle(.foreground.opacity(pointed == day ? 1 : Self.strength(day.turns, of: most)))
                )
                .accessibilityLabel(day.date.formatted(date: .long, time: .omitted))
                .accessibilityValue("\(day.turns) turns")
            }
            .chartXScale(domain: -0.5 ... Double(UsageDigest.weeks) - 0.5)
            .chartYScale(domain: -0.5 ... 6.5)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(width: Self.width, height: Self.height)
            .usageInk()
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase {
                    pointed = day(at: point)
                } else {
                    pointed = nil
                }
            }
        }
        .accessibilityLabel("Turns per day, last \(UsageDigest.weeks) weeks")
    }

    private var caption: String {
        guard let pointed else { return "Last \(UsageDigest.weeks) weeks" }

        let day = pointed.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        return "\(day) · \(pointed.turns) \(pointed.turns == 1 ? "turn" : "turns")"
    }

    private func day(at point: CGPoint) -> UsageDigest.Day? {
        let index = Int(point.x / Self.pitch) * 7 + Int(point.y / Self.pitch)
        return days.indices.contains(index) ? days[index] : nil
    }

    private static func strength(_ turns: Int, of most: Int) -> Double {
        let step = (4 * Double(turns) / Double(most)).rounded(.up)
        return [0.32, 0.52, 0.76, 1][min(max(Int(step), 1), 4) - 1]
    }
}
#endif
