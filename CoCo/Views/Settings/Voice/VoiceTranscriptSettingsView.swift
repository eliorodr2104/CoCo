#if os(macOS)
import SwiftUI

/// Transcript presentation, plus an honest placeholder for voice input.
struct VoiceTranscriptSettingsView: View {

    let services: AppServices

    var body: some View {
        Form {
            Section {
                Toggle("Show message timestamps", isOn: binding(\.showsTimes))
                Toggle("Expand tool steps automatically", isOn: binding(\.opensToolSteps))

                LabeledContent("Body text size") {
                    HStack(spacing: 6) {
                        Text("\(Int(services.devicePreferences.bodyPointSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Stepper(
                            "Body text size",
                            value: binding(\.bodyPointSize),
                            in   : 14...24,
                            step : 1
                        )
                        .labelsHidden()
                    }
                }
            } header: {
                Text("Transcript")
            } footer: {
                Text("Projects can override timestamps and tool steps.")
            }

            Section {
                Toggle(isOn: .constant(false)) {
                    Text("Voice input")
                    Text("Live dictation engine not yet connected.")
                }
                .disabled(true)

                Label {
                    Text("macOS Dictation already works in the composer. Press Fn Fn or ⌃⌃, as set in System Settings › Keyboard › Dictation.")
                } icon: {
                    Image(systemName: "info.circle")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            } header: {
                HStack {
                    Text("Voice & Dictation")
                    StatusPill(title: "Not available yet")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<ConversationPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { services.devicePreferences[keyPath: keyPath] },
            set: { newValue in
                var updated = services.devicePreferences
                updated[keyPath: keyPath] = newValue
                services.saveDevicePreferences(updated)
            }
        )
    }
}

#Preview("Voice & Transcript · Dark") {
    VoiceTranscriptSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 440)
        .preferredColorScheme(.dark)
}
#endif
