#if os(macOS)
import SwiftUI

/// What the chat's agent has used: its context, the plan, this session and the week. A block with nothing to tell
/// is left out.
struct UsagePopover: View {

    let provider  : ModelProvider
    let model     : String
    /// Nil before the agent's first turn here.
    let usage     : SessionUsage?
    /// As it is for `model`.
    let context   : SessionUsage.Context
    let limits    : ProviderLimits?
    let loadWeek  : () async -> UsageWeek?
    let onSettings: () -> Void
    var cliProxyLimitsState: CLIProxyLimitsLoadState? = nil
    var cliProxyRouting    : CLIProxyRoutingStrategy? = nil
    var cliProxyHasMgmtKey : Bool = false
    var cliProxyModelID    : String = ""
    var onRefreshCLIProxy  : (() -> Void)? = nil

    @State
    private var week: UsageWeek?

    /// Agents that tell how much of a plan is left, each in its own time.
    private var tellsPlan: Bool {
        provider == .codex || provider == .claudeCode || provider == .cliProxy
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            section("Context") {
                fullness
            }

            let hasMatchingProxyPool: Bool = {
                guard provider != .cliProxy,
                      let accounts = cliProxyLimitsState?.snapshot?.accounts else { return false }
                return CLIProxyPooledLimits.build(from: accounts).contains { $0.modelProvider == provider }
            }()
            if (provider == .cliProxy || hasMatchingProxyPool), let cliProxyLimitsState {
                VStack(alignment: .leading, spacing: 0) {
                    Divider()
                    CLIProxyUsagePopoverSection(
                        state           : cliProxyLimitsState,
                        routingStrategy : provider == .cliProxy ? cliProxyRouting : nil,
                        hasManagementKey: cliProxyHasMgmtKey,
                        modelID         : cliProxyModelID,
                        filterProvider  : provider == .cliProxy ? nil : provider,
                        onRefresh       : onRefreshCLIProxy
                    )
                    .padding(.vertical, 16)
                }
            } else if let limits {
                section("Plan", detail: "updated \(Self.age(of: limits.readAt))") {
                    ForEach(limits.windows, id: \.self) { window in
                        PlanLimitRow(window: window)
                    }
                }
            } else if !tellsPlan, usage != nil {
                section("Plan") {
                    quiet("\(provider.title) doesn’t report plan limits")
                }
            }

            if let usage, usage.turns > 0 || usage.cost != nil {
                section("This session", detail: Self.turns(usage.turns)) {
                    if usage.turnsWithTokens > 0 {
                        tokens(of: usage)
                    }
                    if let cost = usage.cost {
                        Text("\(UsageWording.cost(cost)) estimated cost")
                            .usageCaption()
                    }
                }
            }

            if let week {
                section("Last 7 days", detail: Self.turns(week.turns)) {
                    UsageWeekChart(week: week)
                }
            }

            Divider()

            Button(action: onSettings) {
                Label("Provider Settings", systemImage: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.primary)
            .padding(.vertical, 16)
        }
        .padding(.horizontal, 20)
        .frame(width: 320, alignment: .leading)
        .task(id: usage?.turns) {
            week = await loadWeek()
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            ProviderIcon(provider: provider, size: 20, showsBadge: false)
            Text(provider.title)
                .font(.system(size: 14, weight: .semibold))
            Spacer(minLength: 8)
            Text(model)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var fullness: some View {
        let wording = UsageWording.context(context, of: provider)

        if context == .waiting || context == .unreported {
            quiet(wording)
        } else {
            Text(wording)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
        }
        // One point is no line.
        if let points = usage?.points, points.count > 1 {
            ContextChart(points: points)
        }
    }

    private func tokens(of usage: SessionUsage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                figure(usage.inputTokens, "in")
                if usage.cachedTokens > 0 {
                    figure(usage.cachedTokens, "cached")
                }
                figure(usage.outputTokens, "out")
            }
            if usage.turnsWithTokens < usage.turns {
                Text("Tokens from \(usage.turnsWithTokens) of \(usage.turns) turns")
                    .usageCaption()
            }
        }
    }

    /// One of the columns, all as wide.
    private func figure(_ tokens: Int, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(UsageWording.tokens(tokens))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
            Text(name)
                .usageCaption()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func quiet(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }

    /// A part of the popover, under a line that parts it from the one before.
    private func section(
        _ title: String,
        detail : String? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title)
                        .usageCaption()
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let detail {
                        Text(detail)
                            .usageCaption()
                    }
                }
                content()
            }
            .padding(.vertical, 16)
        }
    }

    private static func turns(_ count: Int) -> String {
        count == 1 ? "1 turn" : "\(count) turns"
    }

    private static func age(of date: Date) -> String {
        Date.now.timeIntervalSince(date) < 60 ? "just now" : date.formatted(.relative(presentation: .named))
    }
}
#endif
