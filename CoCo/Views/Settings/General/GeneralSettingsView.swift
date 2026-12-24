#if os(macOS)
import SwiftUI

/// App-wide composing, new-chat, and setup behavior. Per-project overrides live in
/// `ProjectsSettingsView`, transcript options in `VoiceTranscriptSettingsView`.
struct GeneralSettingsView: View {

    @Bindable
    var services: AppServices

    var body: some View {
        Form {
            if services.didRecoverPreferencesFromFile {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Preferences file was unreadable")
                                .font(.callout.weight(.medium))
                            Text("Safe defaults were loaded. The unreadable file is kept, as preferences.corrupt-….json.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button("Repair & Save Defaults") {
                            services.repairMalformedPreferences()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section {
                Toggle("Send messages with ⌘Return", isOn: Binding(
                    get: { services.devicePreferences.sendsWithCommandReturn },
                    set: { newValue in
                        var updated = services.devicePreferences
                        updated.sendsWithCommandReturn = newValue
                        services.saveDevicePreferences(updated)
                    }
                ))
            } header: {
                Text("Composer")
            } footer: {
                Text("When off, Return sends and ⇧Return adds a line. Projects can override this.")
            }

            Section {
                Toggle("Show usage dashboard on new chat", isOn: Binding(
                    get: { services.appPreferences.showsUsageOnNewChat },
                    set: { newValue in
                        var updated = services.appPreferences
                        updated.showsUsageOnNewChat = newValue
                        services.saveAppPreferences(updated)
                    }
                ))
            } header: {
                Text("New Chat")
            } footer: {
                Text("Shown once an agent is ready and there are \(UsageDigest.minimumTurns) turns over \(UsageDigest.minimumDays) days to look at.")
            }

            UsageSettingsSection(services: services)

            Section("Onboarding") {
                LabeledContent("Guided setup") {
                    Button("Set Up Agents…") {
                        services.isOnboardingPresented = true
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("General Settings · Dark") {
    GeneralSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 480)
        .preferredColorScheme(.dark)
}

#Preview("General Settings · Light") {
    GeneralSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 480)
        .preferredColorScheme(.light)
}
#endif
