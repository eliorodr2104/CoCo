#if os(macOS)
import SwiftUI

/// Default permission policy, saved rules, and redacted diagnostics in one pane.
struct PermissionsDiagnosticsView: View {

    let services: AppServices

    var body: some View {
        Form {
            Section {
                Toggle("Allow safe reads automatically", isOn: Binding(
                    get: { services.allowSafeReads },
                    set: { newValue in
                        services.allowSafeReads = newValue
                        services.persistDeviceAppearanceAndEditor()
                    }
                ))
            } header: {
                Text("Default Permissions")
            } footer: {
                Text("Skips confirmation only for read-only workspace tool calls. Writes, commands, and deletes still ask, and a deny rule always wins.")
            }

            PermissionRulesView(services: services)

            ProviderDiagnosticsView(services: services)
        }
        .formStyle(.grouped)
    }
}

#Preview("Permissions & Diagnostics · Dark") {
    PermissionsDiagnosticsView(services: .makePreviewServices())
        .frame(width: 580, height: 600)
        .preferredColorScheme(.dark)
}
#endif
