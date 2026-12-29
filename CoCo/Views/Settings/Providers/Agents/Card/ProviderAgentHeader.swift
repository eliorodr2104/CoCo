#if os(macOS)
import SwiftUI

/// An agent at a glance: which one, how it connects, its version, where it is and how it stands. Until that is known
/// each has its place kept, so nothing moves once it is.
struct ProviderAgentHeader: View {

    static let height: CGFloat = 58

    let provider: ModelProvider
    /// Nil until it was looked for.
    let agent   : ProviderAgent?
    let badge   : ProviderBadge?
    @Binding
    var isOn    : Bool
    let isOpen  : Bool
    let action  : () -> Void

    @State
    private var isHovered = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    /// One CoCo cannot start is off as it is.
    private var canBeOn: Bool {
        agent?.profile != nil || ProviderProfile.defaultProfiles[provider] != nil
    }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    ProviderIconTile(provider: provider, badge: badge)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(provider.title)
                                .font(.system(size: 13, weight: .medium))
                                .fixedSize()
                            kind
                        }
                        .frame(height: 16)
                        place
                            .frame(height: 14)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    ZStack(alignment: .trailing) {
                        if let badge {
                            ProviderBadgeView(badge: badge)
                                .transition(.opacity)
                        } else {
                            ProviderShimmer(width: 68, height: ProviderBadgeView.height)
                                .fixedSize()
                                .transition(.opacity)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(SteadyButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenFacts)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)

            Toggle("\(provider.title) enabled", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.settings)
                .help(isOn ? "Enabled: new chats can go to \(provider.title)" : "Disabled: left out of new chats. Those it answers in go on")
                // Its place is kept, for the badges to be in one line.
                .opacity(canBeOn ? 1 : 0)
                .disabled(!canBeOn)
                .accessibilityHidden(!canBeOn)

            // The row's own button says so already.
            SettingsChevron(isOpen: isOpen)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
        }
        .padding(.horizontal, SettingsRowMetrics.inset)
        .frame(height: Self.height)
        .background(Color.primary.opacity(isHovered ? SettingsInk.selected / 2 : 0))
        .onHover { isHovered = $0 }
        .animation(reducesMotion ? nil : .smooth(duration: 0.3), value: agent == nil)
    }

    /// How it connects, and its version when the place it is in tells.
    private var kind: some View {
        ZStack(alignment: .leading) {
            if let agent {
                HStack(spacing: 7) {
                    StatusPill(title: ProviderAvailability.bridgeBadge(for: provider, bridge: agent.result.bridge))
                    if let version = agent.version {
                        Text(version)
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(SettingsInk.quiet)
                            .lineLimit(1)
                    }
                }
                .transition(.opacity)
            } else {
                ProviderShimmer(width: 64, height: 12)
                    .transition(.opacity)
            }
        }
    }

    private var place: some View {
        ZStack(alignment: .leading) {
            if let agent {
                Text(agent.place)
                    .font(.system(size: 11.5, design: agent.result.executable.isEmpty ? .default : .monospaced))
                    .foregroundStyle(SettingsInk.quiet)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(agent.place)
                    .transition(.opacity)
            } else {
                // Each of its own length, as paths are.
                ProviderShimmer(width: 120 + CGFloat(provider.title.count % 5) * 22, height: 10)
                    .transition(.opacity)
            }
        }
    }

    private var spokenFacts: String {
        guard let agent, let badge else { return "\(provider.title), looking for it" }

        return [
            provider.title,
            badge.title,
            ProviderAvailability.bridgeBadge(for: provider, bridge: agent.result.bridge),
            agent.version.map { "version \($0)" },
            agent.place,
        ]
        .compactMap(\.self)
        .joined(separator: ", ")
    }
}
#endif
