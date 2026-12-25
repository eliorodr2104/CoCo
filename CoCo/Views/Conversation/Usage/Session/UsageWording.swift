import Foundation

/// How counts are said about a session.
nonisolated enum UsageWording {

    /// `48.2k`, `1.2M`.
    static func tokens(_ count: Int) -> String {
        let (value, unit): (Double, String) = switch count {
        case 999_950...: (Double(count) / 1_000_000, "M")
        case 1_000...:   (Double(count) / 1_000, "k")
        default:         (Double(count), "")
        }
        return value.formatted(.number.precision(.fractionLength(0...(value < 100 && !unit.isEmpty ? 1 : 0)))) + unit
    }

    static func context(_ context: SessionUsage.Context, of provider: ModelProvider) -> String {
        switch context {
        case .waiting:                  "Appears after the first answer"
        case .unreported:               "\(provider.title) doesn’t report context"
        case .tokens(let count):        "\(tokens(count)) tokens"
        case .share(let used, let size):
            "\(tokens(used)) of \(tokens(size)) · \((Double(used) / Double(size)).formatted(.percent.precision(.fractionLength(0))))"
        }
    }

    /// `$1.20`, `<$0.01`, `12.5 credits`.
    static func cost(_ cost: AgentCost) -> String {
        guard cost.currency.count == 3 else {
            return "\(cost.amount.formatted(.number.precision(.fractionLength(0...2)))) \(cost.currency)"
        }
        let smallest = 0.01
        return (cost.amount > 0 && cost.amount < smallest ? "<" : "")
            + max(cost.amount, cost.amount > 0 ? smallest : 0).formatted(.currency(code: cost.currency))
    }

    /// `5 hours`, `1 week`.
    static func window(of minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.weeks, .days, .hours, .minutes], width: .wide, maximumUnitCount: 1))
    }
}
