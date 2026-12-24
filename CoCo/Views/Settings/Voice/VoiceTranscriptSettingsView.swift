#if os(macOS)
import SwiftUI

/// Transcript presentation, plus an honest placeholder for voice input.
struct VoiceTranscriptSettingsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(title: "Transcript") {
                SettingsScopedRow(.timestamps, preference: .showsTimes, services: services)
                SettingsScopedRow(.toolSteps, preference: .opensToolSteps, services: services)
                SettingsRow(.bodyTextSize) {
                    SettingsStepper(
                        title: SettingsItem.bodyTextSize.title,
                        range: 14...24,
                        value: Binding(
                            get: { Int(services.devicePreferences.bodyPointSize) },
                            set: { newValue in
                                var updated = services.devicePreferences
                                updated.bodyPointSize = Double(newValue)
                                services.saveDevicePreferences(updated)
                            }
                        )
                    )
                }
            }

            SettingsSection(
                title : "Voice & Dictation",
                footer: "macOS Dictation already works in the composer, with its own shortcut."
            ) {
                StatusPill(title: "Coming soon")
            } content: {
                SettingsToggle(
                    item  : .voiceInput,
                    detail: "CoCo’s own dictation is not built yet.",
                    isOn  : .constant(false)
                )
                .disabled(true)
            }
        }
    }
}

#Preview("Voice & Transcript · Dark") {
    VoiceTranscriptSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 440)
        .preferredColorScheme(.dark)
}
#endif
