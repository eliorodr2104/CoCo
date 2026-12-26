#if os(macOS)
import SwiftUI

/// App-wide composing, new-chat, and setup behavior. Transcript options are in `VoiceTranscriptSettingsView`.
struct GeneralSettingsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            if services.didRecoverPreferencesFromFile {
                SettingsSection(title: "Needs attention") {
                    SettingsNotice(
                        title  : "Preferences file was unreadable",
                        message: "Safe defaults were loaded. The unreadable file is kept, as preferences.corrupt-….json."
                    ) {
                        Button("Repair & Save Defaults") {
                            services.repairMalformedPreferences()
                        }
                    }
                }
            }

            SettingsSection(title: "Composer", footer: "When off, Return sends and ⇧Return adds a line.") {
                SettingsScopedRow(
                    .sendWithCommandReturn,
                    preference: .sendsWithCommandReturn,
                    services  : services
                )
            }

            SettingsSection(
                title : "New Chat",
                footer: "Appears once an agent is ready and you have \(UsageDigest.minimumTurns) turns over \(UsageDigest.minimumDays) days."
            ) {
                SettingsToggle(
                    item: .usageOnNewChat,
                    isOn: Binding(
                        get: { services.appPreferences.showsUsageOnNewChat },
                        set: { newValue in
                            var updated = services.appPreferences
                            updated.showsUsageOnNewChat = newValue
                            services.saveAppPreferences(updated)
                        }
                    )
                )
            }

            UsageSettingsSection(services: services)

            SettingsSection(title: "Onboarding") {
                SettingsRow(.guidedSetup) {
                    Button("Start") {
                        services.isOnboardingPresented = true
                    }
                    .accessibilityLabel("Start Guided Setup")
                }
            }
        }
    }
}

#Preview("General Settings · Dark") {
    GeneralSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 620)
        .preferredColorScheme(.dark)
}

#Preview("General Settings · Light") {
    GeneralSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 620)
        .preferredColorScheme(.light)
}
#endif
