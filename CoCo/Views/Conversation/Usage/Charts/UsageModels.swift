#if os(macOS)
import Charts
import SwiftUI

/// The three most used models, named and counted beside bars that only compare them.
struct UsageModels: View {

    let models: [UsageDigest.Model]

    var body: some View {
        let most = max(models.map(\.turns).max() ?? 1, 1)

        VStack(alignment: .leading, spacing: 10) {
            Text("Models")
                .usageCaption()

            VStack(spacing: 11) {
                ForEach(models) { model in
                    VStack(spacing: 5) {
                        HStack(spacing: 5) {
                            ProviderIcon(provider: model.provider, size: 12, showsBadge: false)
                            Text(ModelInfo.displayName(for: model.name))
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 6)
                            Text(model.turns.formatted())
                                .usageCaption()
                        }
                        Chart {
                            BarMark(
                                xStart: .value("From", 0),
                                xEnd  : .value("Turns", model.turns),
                                y     : .value("Model", ""),
                                height: .fixed(3)
                            )
                            .cornerRadius(1.5)
                            .foregroundStyle(.foreground)
                        }
                        .chartXScale(domain: 0 ... most)
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartLegend(.hidden)
                        .frame(height: 3)
                        .usageInk()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(ModelInfo.displayName(for: model.name))
                    .accessibilityValue("\(model.turns) turns")
                }
            }
        }
    }
}
#endif
