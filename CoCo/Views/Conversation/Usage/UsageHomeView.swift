#if os(macOS)
import SwiftUI

/// The usage history over the composer, drawn straight on the window's ground: light in dark
/// appearances, ink in light ones, one accent in both. What does not fit is left out whole, so it never
/// scrolls.
struct UsageHomeView: View {

    private static let sideWidth   : CGFloat = 188
    private static let columnGap   : CGFloat = 40
    private static let rowGap      : CGFloat = 30

    let services   : AppServices
    let digest     : UsageDigest
    let projectName: String?
    /// Made-up plan limits to go with a made-up digest; nobody is asked for the real ones then.
    let sampleLimits: ProviderLimits?

    @State
    private var hasEntered: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    init(
        services    : AppServices,
        digest      : UsageDigest,
        projectName : String?,
        sampleLimits: ProviderLimits? = nil
    ) {
        self.sampleLimits = sampleLimits
        self.services    = services
        self.digest      = digest
        self.projectName = projectName
        _hasEntered      = State(initialValue: services.hasShownUsage)
    }

    private var hasDetails: Bool {
        !digest.agents.isEmpty || !digest.models.isEmpty
    }

    private var usesCodex: Bool {
        digest.agents.contains { $0.provider == .codex } || digest.models.contains { $0.provider == .codex }
    }

    private var cliProxyPooled: [CLIProxyPooledLimits.ProviderGroup] {
        guard sampleLimits == nil,
              let store = services.cliProxyStore,
              store.configuration.isInUse,
              store.configuration.hasUsableManagementKey,
              let snapshot = store.limitsState.snapshot else {
            return []
        }
        return CLIProxyPooledLimits.build(from: snapshot.accounts)
    }

    var body: some View {
        let pooled = cliProxyPooled
        ViewThatFits {
            wide(heading: true, details: hasDetails, limits: usesCodex, pooled: pooled)
            wide(heading: false, details: hasDetails, limits: usesCodex, pooled: pooled)
            wide(heading: true, details: false, limits: false, pooled: [])
            wide(heading: false, details: false, limits: false, pooled: [])
            narrow(details: !digest.agents.isEmpty)
            narrow(details: false)
            UsageSummary(digest: digest, axis: .horizontal)
            Color.clear
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .offset(y: hasEntered || reducesMotion ? 0 : 56)
        .opacity(hasEntered ? 1 : 0)
        .onAppear {
            services.hasShownUsage = true
            guard !hasEntered else { return }

            withAnimation(reducesMotion ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.7, 0.2, 1, duration: 0.7)) {
                hasEntered = true
            }
        }
        .task {
            if sampleLimits == nil {
                await services.refreshCodexLimits()
                await services.cliProxyStore?.refreshLimits(force: false)
            }
        }
    }

    private func wide(
        heading: Bool,
        details: Bool,
        limits : Bool,
        pooled : [CLIProxyPooledLimits.ProviderGroup]
    ) -> some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            if heading {
                title
            }
            HStack(alignment: .top, spacing: Self.columnGap) {
                UsageHeatmap(days: digest.days)
                UsageSummary(digest: digest, axis: .vertical)
                    .frame(width: Self.sideWidth, alignment: .leading)
            }
            if details {
                HStack(alignment: .top, spacing: Self.columnGap) {
                    if !digest.agents.isEmpty {
                        UsageTrend(agents: digest.agents)
                            .frame(width: UsageHeatmap.width)
                    }
                    if !digest.models.isEmpty {
                        UsageModels(models: digest.models)
                            .frame(width: digest.agents.isEmpty ? UsageHeatmap.width : Self.sideWidth)
                    }
                }
            }
            if !pooled.isEmpty {
                CLIProxyHomeLimitsStrip(groups: pooled)
            } else if limits {
                UsageLimits(limits: sampleLimits ?? services.planLimits[.codex])
            }
        }
        .fixedSize()
        .padding(.vertical, 12)
    }

    private func narrow(details: Bool) -> some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            UsageSummary(digest: digest, axis: .horizontal)
            UsageHeatmap(days: digest.days)
            if details {
                UsageTrend(agents: digest.agents)
                    .frame(width: UsageHeatmap.width)
            }
        }
        .fixedSize()
        .padding(.vertical, 12)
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
