#if os(macOS)
import SwiftUI

/// The adapter that lets a CLI speak ACP: how it stands, its version and what it is for, with the way to it and back.
struct ProviderAdapterBlock: View {

    private static let tile: CGFloat = 40

    let agent    : ProviderAgent
    let adapter  : ACPAdapterRecommendation
    let isBusy   : Bool
    /// Whether its command and the button for it are already above.
    let isOffered: Bool
    let onInstall: () -> Void
    let onUse    : () -> Void
    let onLeave  : () -> Void

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let state  = ProviderAdapterState(agent)
        let accent = Color(theme.accentColorName)
        let tint   = state == .missing ? .orange : accent

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(SettingsInk.word(tint, in: colorScheme, on: theme))
                    .frame(width: Self.tile, height: Self.tile)
                    .background(tint.opacity(0.16), in: CoCoRadii.shape(CoCoRadii.control))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("ACP adapter")
                            .font(.system(size: 14, weight: .semibold))
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                        StatusPill(title: state.title, color: state.color ?? .secondary)
                        if let version = state == .inUse ? agent.version : agent.adapterVersion {
                            Text(version)
                                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(SettingsInk.quiet)
                                .lineLimit(1)
                                .accessibilityLabel("Version \(version)")
                        }
                    }
                    Text(state.role)
                        .font(.system(size: 12))
                        .foregroundStyle(SettingsInk.quiet)
                        .lineLimit(1)
                        .help(adapter.summary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                actions(state)
            }

            switch state {
            case .inUse, .installed:
                ProviderDetailRow(title: "Package") {
                    Text(adapter.packageName)
                        .font(.system(size: 12, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(agent.adapterPath ?? adapter.packageName)
                }
            case .missing, .notInstalled:
                if !isOffered {
                    ProviderCommandBox(command: adapter.installCommand)
                }
            }
        }
        .providerPanel(tint: tint)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func actions(_ state: ProviderAdapterState) -> some View {
        HStack(spacing: 8) {
            switch state {
            case .inUse, .missing:
                // Installing puts its own way of starting it back, which would undo what the person changed.
                if state == .inUse, agent.adapterPath != nil, !agent.isCustomized {
                    ProviderIconButton(
                        title : "Update with npm…",
                        symbol: "arrow.down.circle",
                        isBusy: isBusy,
                        action: onInstall
                    )
                }
                ProviderIconButton(title: "Switch Back to CLI", symbol: "arrow.uturn.backward", action: onLeave)
                    .disabled(isBusy)
            case .installed where !isOffered:
                ProviderActionButton(title: "Connect with ACP", symbol: "point.3.connected.trianglepath.dotted", isBusy: isBusy, action: onUse)
            case .notInstalled where !isOffered:
                ProviderActionButton(title: "Install & Connect…", symbol: "arrow.down.circle", isBusy: isBusy, action: onInstall)
            case .installed, .notInstalled:
                EmptyView()
            }
        }
    }
}
#endif
