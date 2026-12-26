#if os(macOS)
import SwiftUI

/// What one project does its own way, each with what it would inherit and the way back to it.
struct ProjectOverridesSection: View {

    let services: AppServices
    let project : SidebarProject

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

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
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(
                override.isEmpty
                    ? SettingsInk.quiet
                    : SettingsInk.word(Color(theme.accentColorName), in: colorScheme, on: theme)
            )
            .disabled(override.isEmpty)
            .help("Follow this Mac’s settings again")
            .accessibilityLabel("Reset All Overrides")
        } content: {
            SettingsRow(title: "Preferred provider", isScoped: true) {
                EmptyView()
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
