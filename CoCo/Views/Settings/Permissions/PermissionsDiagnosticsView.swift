#if os(macOS)
import SwiftUI

/// Default permission policy, saved rules, and redacted diagnostics in one pane.
struct PermissionsDiagnosticsView: View {

    let services: AppServices

    var body: some View {
        SettingsPane {
            SettingsSection(
                title : "Default Permissions",
                footer: "A deny rule always wins, and a project cannot widen this."
            ) {
                SettingsToggle(
                    item  : .safeReads,
                    detail: "Only reads inside the project. Writes, commands, and deletes still ask.",
                    isOn  : Binding(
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
