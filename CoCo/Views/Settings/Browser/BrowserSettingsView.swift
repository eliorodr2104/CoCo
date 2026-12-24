#if os(macOS)
import SwiftUI

/// Link handling today, and the preview and agent-control policy for `COCO-022`.
struct BrowserSettingsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(title: "Links") {
                SettingsRow(.openLinks) {
                    HStack(spacing: 8) {
                        SettingsStatusDot(color: .green)
                        Text("Default system browser")
                            .font(.system(size: 12.5))
                    }
                }
            }

            SettingsSection(
                title : "Project Preview",
                footer: "Not built yet: until then, links open in your default browser."
            ) {
                StatusPill(title: "Coming soon")
            } content: {
                SettingsToggle(
                    item  : .isolatedPreview,
                    detail: "It won’t share cookies with your browser.",
                    isOn  : Binding(
                        get: { services.appPreferences.prefersIsolatedPreview },
                        set: { newValue in
                            var updated = services.appPreferences
                            updated.prefersIsolatedPreview = newValue
                            services.saveAppPreferences(updated)
                        }
                    )
                )
            }

            SettingsSection(title: "Agent Access") {
                SettingsToggle(
                    item  : .agentBrowser,
                    detail: "Not built yet. Each session will need your explicit approval.",
                    isOn  : .constant(false)
                )
                .disabled(true)
            }
        }
    }
}

#Preview("Browser Settings · Dark") {
    BrowserSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 420)
        .preferredColorScheme(.dark)
}
#endif
