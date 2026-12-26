#if os(macOS)
import SwiftUI

extension OnboardingProviderDetailView {

    /// Under the installed CLI while it can still be connected over ACP, the recommended way to use it: what the footer's
    /// `Connect` adds, then how that goes. CLI verification stays beside the folder icon above.
    func acpConnection(_ adapter: ACPAdapterRecommendation) -> some View {
        let plan  = ACPAdapterPlan(adapter: adapter)
        let phase = viewModel.acpSetup(of: provider)

        return VStack(
            alignment: .leading,
            spacing  : 12
        ) {
            if phase == .ready {
                HStack(spacing: 9) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                    Text(viewModel.installedACPAdapterPaths[provider] == nil ? "Connect adds its ACP adapter" : "Connect uses its ACP adapter")
                        .font(.system(size: 12.5))
                        .lineLimit(1)
                    StatusPill(title: "Recommended", color: .primary)
                }
                .foregroundStyle(.secondary)
                .help(adapter.summary)
                .accessibilityElement(children: .combine)
                .accessibilityHint(adapter.summary)
                .transition(.opacity)
            } else {
                ProviderStatusLine(text: phase.title(for: plan), badge: phase.badge, output: phase.output)
                    .transition(.opacity)
            }

            if let command = phase.command(for: plan) {
                ProviderCommandBox(command: command) {}
            }
        }
        .padding(.top, 2)
    }
}
#endif
