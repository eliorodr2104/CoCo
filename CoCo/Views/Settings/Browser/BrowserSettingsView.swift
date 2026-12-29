#if os(macOS)
import SwiftUI

/// Link handling today, and the preview and agent-control policy for `COCO-022`.
struct BrowserSettingsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(title: "Links") {
                SettingsRow(.openLinks) {
                    Text("Default browser")
                        .font(.system(size: 12.5))
                        .foregroundStyle(SettingsInk.quiet)
                }
            }

            SettingsSection(
                title : "Project Preview",
                footer: "The preview won’t share cookies with your browser."
            ) {
                StatusPill(title: "Coming soon")
            } content: {
                SettingsToggle(
                    item: .isolatedPreview,
                    isOn: Binding(
                        get: { services.appPreferences.prefersIsolatedPreview },
                        set: { newValue in
                            var updated = services.appPreferences
                            updated.prefersIsolatedPreview = newValue
                            services.saveAppPreferences(updated)
                        }
                    )
                )
            }

            SettingsSection(
                title : "Agent Access",
                footer: "Each session will need your approval."
            ) {
                StatusPill(title: "Coming soon")
            } content: {
                SettingsToggle(item: .agentBrowser, isOn: .constant(false))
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
