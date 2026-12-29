#if os(macOS)
import SwiftUI

/// Everything there is to know before npm installs or updates an ACP adapter, then how it goes, down to whether the
/// agent answers. Settings and the onboarding both ask with it. Closed meanwhile, the work goes on.
struct ACPAdapterSheet: View {

    private static let width: CGFloat = 500

    let plan     : ACPAdapterPlan
    let phase    : ACPSetupPhase
    let onInstall: () -> Void
    let onTest   : () -> Void

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "shippingbox")
                        .accessibilityHidden(true)
                    Text(plan.adapter.packageName)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(plan.version)
                        .monospacedDigit()
                        .fixedSize()
                        .accessibilityLabel("Version \(plan.version)")
                }
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
                .lineLimit(1)
                .textSelection(.enabled)

                ProviderCommandBox(command: plan.command)
            }

            progress

            buttons
        }
        .padding(22)
        .frame(width: Self.width)
        .background(Color(theme.surfaceColorName))
        .animation(reducesMotion ? nil : .smooth(duration: 0.28), value: phase)
        .onChange(of: phase) { _, new in
            // Whoever opened the sheet tells what came of the test.
            if case .tested(let test) = new, test != .checking { return }
            AccessibilityNotification.Announcement(new.title(for: plan)).post()
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            ProviderIcon(provider: plan.adapter.provider, size: 24, showsBadge: false)
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(SettingsInk.field), in: CoCoRadii.shape(CoCoRadii.codeBox))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text(plan.title)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(plan.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsInk.quiet)
            }
            .lineLimit(1)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 16) {
            ProviderStepStrip(steps: phase.steps(for: plan))

            ProviderStatusLine(text: phase.title(for: plan), badge: phase.badge, output: phase.output)

            if let command = phase.command(for: plan) {
                // Whether npm runs after that is for the person to say.
                ProviderCommandBox(command: command, onRan: phase == .tested(.signInRequired) ? onTest : {})
                    .transition(.opacity)
            }
        }
        .providerPanel(tint: phase.badge.color)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Spacer()
            if phase != .tested(.connected) {
                Button(dismissTitle) { dismiss() }
                    .buttonStyle(.settings)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.cancelAction)
                    .help(phase.isBusy ? "Closes this. The work goes on." : "")
            }
            primary
                .keyboardShortcut(.defaultAction)
        }
    }

    private var dismissTitle: String {
        switch phase {
        case .ready:                                       "Cancel"
        case .installing, .switching, .tested(.checking):  "Hide"
        case .tested, .failed:                             "Close"
        }
    }

    @ViewBuilder
    private var primary: some View {
        switch phase {
        case .ready, .installing, .switching, .tested(.checking):
            ProviderActionButton(title: plan.actionTitle, symbol: "arrow.down.circle", isBusy: phase.isBusy, action: onInstall)
        case .failed:
            ProviderActionButton(title: "Try Again", symbol: "arrow.clockwise", isBusy: false, action: onInstall)
        case .tested(.connected):
            ProviderActionButton(title: "Done", symbol: "checkmark", isBusy: false) { dismiss() }
        case .tested:
            ProviderActionButton(title: "Test Again", symbol: "antenna.radiowaves.left.and.right", isBusy: false, action: onTest)
        }
    }
}

#Preview("ACP Adapter · Install · Dark") {
    if let adapter = ACPAdapterRecommendation.recommendation(for: .claudeCode) {
        ACPAdapterSheet(plan: ACPAdapterPlan(adapter: adapter), phase: .ready, onInstall: {}, onTest: {})
            .preferredColorScheme(.dark)
    }
}

#Preview("ACP Adapter · Update · Light") {
    if let adapter = ACPAdapterRecommendation.recommendation(for: .codex) {
        ACPAdapterSheet(
            plan     : ACPAdapterPlan(adapter: adapter, installed: "0.9.2", update: ACPAdapterVersion("0.10.0")),
            phase    : .installing,
            onInstall: {},
            onTest   : {}
        )
        .preferredColorScheme(.light)
    }
}
#endif
