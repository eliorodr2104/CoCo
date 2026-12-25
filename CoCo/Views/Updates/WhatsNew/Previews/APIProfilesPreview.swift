#if os(macOS)
import SwiftUI

/// The profiles of Settings → Providers: the same choice of servers, and of what carries the chats.
struct APIProfilesPreview: View {

    @State
    private var kind = APIProfileKind.openRouter

    @State
    private var runner = APIRunner.claude

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        VStack(spacing: 14) {
            SettingsSegmented(title: "API profile", values: APIProfileKind.allCases, label: \.title, selection: $kind)

            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    ZStack {
                        ProviderIcon(provider: kind.provider, size: 24, weight: .medium, showsBadge: false)
                            .id(kind)
                            .transition(.opacity)
                    }
                    .frame(width: 48, height: 48)
                    .background(Color.primary.opacity(0.06), in: CoCoRadii.shape(CoCoRadii.codeBox))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(kind.title)
                            .font(.system(size: 15, weight: .semibold))
                        Text(kind.suggestedBaseURL.isEmpty ? "https://your.server" : kind.suggestedBaseURL)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                    .contentTransition(.opacity)
                    Spacer(minLength: 8)
                    StatusPill(title: kind.needsKey ? "Needs a key" : "Key optional", color: .primary)
                }
                .padding(.horizontal, SettingsRowMetrics.inset)
                .frame(height: 76)
                .accessibilityElement(children: .combine)

                line
                SettingsRow("Runs through") {
                    SettingsSegmented(title: "Runs through", values: APIRunner.allCases, label: \.title, selection: $runner)
                }
                line
                SettingsRow("Keys are kept in") {
                    Label("macOS Keychain", systemImage: "key.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 12.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
            }
            // The rows have the margins of a card, and this one has its own.
            .padding(.horizontal, -SettingsRowMetrics.inset)
            .animation(reducesMotion ? nil : .easeOut(duration: 0.2), value: kind)
        }
        .frame(maxHeight: .infinity)
    }

    private var line: some View {
        Rectangle()
            .fill(Color.primary.opacity(SettingsInk.hairline))
            .frame(height: 1)
            .padding(.horizontal, SettingsRowMetrics.inset)
    }
}
#endif
