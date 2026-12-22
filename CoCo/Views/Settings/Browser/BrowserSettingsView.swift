#if os(macOS)
import SwiftUI

/// Link handling today, and the preview and agent-control policy for `COCO-022`.
struct BrowserSettingsView: View {

    let services: AppServices

    var body: some View {
        Form {
            Section("Links") {
                LabeledContent("Open links in") {
                    HStack(spacing: 8) {
                        Text("Default system browser")
                        StatusPill(title: "Active", color: .green)
                    }
                }
            }

            Section {
                Toggle("Prefer an isolated preview when it ships", isOn: Binding(
                    get: { services.appPreferences.prefersIsolatedPreview },
                    set: { newValue in
                        var updated = services.appPreferences
                        updated.prefersIsolatedPreview = newValue
                        services.saveAppPreferences(updated)
                    }
                ))
            } header: {
                HStack {
                    Text("Project Preview")
                    StatusPill(title: "Coming with COCO-022")
                }
            } footer: {
                Text("The preview is not built yet, so links open in your default browser either way. It will not share cookies with your browser.")
            }

            Section {
                Toggle(isOn: .constant(false)) {
                    Text("Agent browser control")
                    Text("Off. When available, each session will need your explicit approval.")
                }
                .disabled(true)
            } header: {
                Text("Agent Access")
            }
        }
        .formStyle(.grouped)
    }
}

#Preview("Browser Settings · Dark") {
    BrowserSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 420)
        .preferredColorScheme(.dark)
}
#endif
