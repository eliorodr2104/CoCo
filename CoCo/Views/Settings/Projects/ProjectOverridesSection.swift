#if os(macOS)
import SwiftUI

/// What one project does its own way, each with what it would inherit and the way back to it.
struct ProjectOverridesSection: View {

    let services: AppServices
    let project : SidebarProject

    var body: some View {
        let override = services.projectOverrides[project.id] ?? ProjectSettingsOverride(projectID: project.id)

        SettingsSection(
            title : "\(project.name) Overrides",
            footer: "The provider applies to new chats. Permissions cannot be widened here.",
            item  : .projectOverrides
        ) {
            Button("Reset All") {
                services.resetProjectOverride(for: project.id)
            }
            .disabled(override.isEmpty)
            .accessibilityLabel("Reset All Overrides")
        } content: {
            SettingsRow(title: "Preferred provider", isScoped: true) {
                SettingsScopeNote(
                    title       : "Preferred provider",
                    isOverridden: override.preferredProvider != nil,
                    inherited   : "the composer’s choice"
                ) {
                    services.changeOverride(of: project.id) { $0.preferredProvider = nil }
                }
            } control: {
                Picker("Preferred provider", selection: Binding(
                    get: { override.preferredProvider },
                    set: { provider in services.changeOverride(of: project.id) { $0.preferredProvider = provider } }
                )) {
                    Text("Inherit").tag(ModelProvider?.none)
                    ForEach(ModelProvider.allCases, id: \.self) { Text($0.title).tag(ModelProvider?.some($0)) }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                .fixedSize()
            }

            SettingsScopedRow(.sendWithCommandReturn, preference: .sendsWithCommandReturn, services: services)
            SettingsScopedRow(.timestamps, preference: .showsTimes, services: services)
            SettingsScopedRow(.toolSteps, preference: .opensToolSteps, services: services)
        }
    }
}
#endif
