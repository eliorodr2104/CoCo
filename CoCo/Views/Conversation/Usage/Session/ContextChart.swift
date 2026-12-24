#if os(macOS)
import Charts
import SwiftUI

/// How the context grew turn by turn, and where the agent compacted it.
struct ContextChart: View {

    let points: [SessionUsage.Point]

    @State
    private var turn: Int?

    private var chosen: SessionUsage.Point? {
        turn.flatMap { turn in points.min { abs($0.turn - turn) < abs($1.turn - turn) } }
    }

    var body: some View {
        // With some room above, or a level line would look like a full context.
        let most = Double(max(points.map(\.tokens).max() ?? 1, 1)) * 1.25

        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Turn", point.turn), y: .value("Tokens", point.tokens))
                    .foregroundStyle(
                        .linearGradient(
                            stops: [
                                .init(color: .primary.opacity(0.12), location: 0),
                                .init(color: .primary.opacity(0), location: 1),
                            ],
                            startPoint: .top,
                            endPoint  : .bottom
                        )
                    )
                LineMark(x: .value("Turn", point.turn), y: .value("Tokens", point.tokens))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(.foreground)
            }
            ForEach(points.filter(\.wasCompacted)) { point in
                RuleMark(x: .value("Turn", point.turn))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .foregroundStyle(Color.secondary)
                    .annotation(position: .top, spacing: 1, overflowResolution: .init(x: .fit, y: .disabled)) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Color.secondary)
                            .help("Compacted in turn \(point.turn)")
                    }
            }
            if let chosen {
                PointMark(x: .value("Turn", chosen.turn), y: .value("Tokens", chosen.tokens))
                    .symbolSize(48)
                    .foregroundStyle(.foreground)
            }
        }
        .chartXSelection(value: $turn)
        .chartXScale(domain: (points.first?.turn ?? 0) ... (points.last?.turn ?? 1))
        .chartYScale(domain: 0 ... most)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 56)
        .padding(.top, points.contains(where: \.wasCompacted) ? 12 : 2)
        .usageInk()
        .overlay(alignment: .topLeading) {
            if let chosen {
                Text("Turn \(chosen.turn) · \(UsageWording.tokens(chosen.tokens))\(chosen.wasCompacted ? ", compacted" : "")")
                    .usageCaption()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Context by turn")
        .accessibilityValue(
            points.suffix(8)
                .map { "Turn \($0.turn): \(UsageWording.tokens($0.tokens))\($0.wasCompacted ? ", compacted" : "")" }
                .joined(separator: ". ")
        )
    }
}
#endif
