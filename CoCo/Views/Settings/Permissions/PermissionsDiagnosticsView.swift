#if os(macOS)
import SwiftUI

/// Default permission policy, saved rules, and redacted diagnostics in one pane.
struct PermissionsDiagnosticsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : "Default Permissions",
                footer: "Only reads inside the project. A deny rule always wins, and projects can’t widen this."
            ) {
                SettingsToggle(
                    item: .safeReads,
                    isOn: Binding(
                        get: { services.allowSafeReads },
                        set: { newValue in
                            services.allowSafeReads = newValue
                            services.persistDeviceAppearanceAndEditor()
                        }
                    )
                )
            }

            PermissionRulesView(services: services)

            ProviderDiagnosticsView(services: services)
        }
    }
}

#Preview("Permissions & Diagnostics · Dark") {
    PermissionsDiagnosticsView(services: .makePreviewServices())
        .frame(width: 580, height: 600)
        .preferredColorScheme(.dark)
}
#endif
